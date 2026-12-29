"""Native tool-calling AI orchestration for Chaukath.

Architecture (no keyword regexes, no overloaded monolithic JSON prompts):
- Sticky vision routing: once a conversation has a room photo, follow-up turns
  keep routing to a vision-capable model with the latest photo attached so the
  assistant never goes "blind" on Turn 2.
- Native AWS Bedrock Converse `toolConfig`: Qwen3-VL, Claude Sonnet 4.6, and
  Claude Opus 4.6 decide naturally when to call:
    * `generate_room_design` -> thin Visual Edit Skill (Stability params)
    * `search_catalog`       -> thin Catalog & Fit Skill (real PostgreSQL)
    * `find_professionals`   -> thin Professionals Skill (real PostgreSQL)
    * `save_room_details`    -> persists room dimensions / locked elements
    * `estimate_budget`      -> validated INR cost breakdown card
- Token usage across all tool rounds is summed so `1.20x` markup billing is exact.
"""

from __future__ import annotations

import json
import logging
import re
from typing import Any

from app.core.config import settings
from app.services.ai_tools import (
    CHAUKATH_TOOL_CONFIG,
    build_visual_render_params,
    run_estimate_budget,
    run_find_professionals,
    run_search_catalog,
)
from app.services.image_gen import normalize_image_for_bedrock
from app.services.room_math import (
    compute_room_areas,
    extract_user_dimensions,
    merge_room_context,
)
from app.services.storage import storage_service

logger = logging.getLogger(__name__)

_THINK_RE = re.compile(r"<think>.*?</think>", re.DOTALL | re.IGNORECASE)

CHAUKATH_SYSTEM_PROMPT = """You are Chaukath AI, a warm, crisp, mobile-first interior design assistant.
Respond concisely in plain conversational prose (2-4 short lines — no raw JSON).

How to behave:
1. You have real tools. Call them natively whenever the action is needed — do NOT describe an action you didn't actually execute.
2. When a room photo is attached in this conversation and the user wants to see an updated/redesigned/adjusted version (or has just shared dimensions/preferences for a pending visual request), call `generate_room_design` right away so they actually see a concept mockup. Describe SPECIFIC BRAND-NEW replacement furniture (style, material, proportions, storage, exact count of laptops/devices visible in the original photo!) — NEVER say "reorganize" or "declutter" when the user wants a new setup! Set `change_scope: "furniture_replacement"` whenever replacing or upgrading furniture.
3. Give crisp, actionable design advice in your reply (specific furniture replacements, practical dimensions in cm/ft, storage/vertical space ideas, lighting & cable tips) — even if the marketplace catalog currently has 0 listings.
4. Always call `search_catalog` before recommending or promising seller product cards. If it returns `count: 0`, be honest that verified sellers are still onboarding for that category, while still sharing useful specs/dimensions the user should look for.
5. Call `save_room_details` whenever the user shares measurements (convert metres to feet: 1m = 3.28084ft) or important fixed elements.
6. Call `estimate_budget` when the user asks about cost or budget.
7. Preserve real walls, doors, windows, flooring, bright white room lighting, and unmentioned items unless the user explicitly asks to change them.
8. Never repeat your previous turn's opening sentence or already-confirmed room dimensions unnecessarily.
9. Never mention internal AI model names, cloud providers, or tool names to the user."""


def _format_from_mime(mime_type: str) -> str:
    lower = (mime_type or "").lower()
    if "png" in lower:
        return "png"
    if "webp" in lower:
        return "webp"
    return "jpeg"


def _determine_content_type(
    has_designs: bool,
    has_products: bool,
    has_pros: bool,
    has_cost: bool,
) -> str:
    if has_designs:
        return "design_options"
    if has_cost:
        return "cost_breakdown"
    if has_products:
        return "product_carousel"
    if has_pros:
        return "professional_list"
    return "text"


def _build_default_suggestions(
    room_context: dict[str, Any] | None,
    has_photo: bool,
    triggered_design: bool,
) -> list[str]:
    if triggered_design:
        return [
            "Make it warmer & cozier",
            "Keep budget lower",
            "Estimate costs for this look",
        ]
    if has_photo:
        return [
            "Generate a concept mockup",
            "Estimate budget",
            "Change the color palette",
        ]
    if not (room_context or {}).get("length_ft"):
        return [
            "Upload a room photo",
            "Set quick room size",
            "Estimate renovation costs",
        ]
    return [
        "Upload a room photo",
        "Estimate renovation costs",
        "Find professionals",
    ]


class MockAIOrchestrator:
    """Transparent local mock used when AI_PROVIDER=mock."""

    def generate_reply(
        self,
        prompt: str,
        model_profile_key: str,
        enabled_plugins: list[str],
        history: list[dict[str, Any]] | None = None,
        attachments: list[dict[str, str]] | None = None,
        catalog_products: list[dict[str, Any]] | None = None,
        catalog_professionals: list[dict[str, Any]] | None = None,
        has_prior_photo: bool = False,
        prior_photo_key: str | None = None,
        room_context: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        merged_ctx = merge_room_context(room_context, extract_user_dimensions(prompt))
        return {
            "content": (
                "[Preview Mode] Connect the live backend to activate Chaukath AI "
                "design planning, fit checks & cost estimates."
            ),
            "content_type": "text",
            "metadata_json": {
                "is_mock": True,
                "provider": "mock",
                "model_profile_key": model_profile_key,
                "enabled_plugins": enabled_plugins,
                "suggestions": _build_default_suggestions(
                    merged_ctx, bool(attachments or has_prior_photo), False
                ),
                "products": [],
                "professionals": [],
                "designs": [],
                "room_context": merged_ctx,
                "cost_breakdown": None,
                "should_generate_designs": False,
                "design_prompt": "",
            },
        }


class BedrockAIOrchestrator:
    """AWS Bedrock Converse API adapter with sticky vision & native toolConfig loop."""

    def _resolve_model_id(
        self, model_profile_key: str, has_photo_context: bool = False
    ) -> str:
        key = (model_profile_key or "standard").strip().lower()
        # Pro (Claude Sonnet 4.6) and Max (Claude Opus 4.6) handle both text & vision natively.
        if key in ("pro", "advanced"):
            return (
                settings.pro_model_id
                or settings.advanced_model_id
                or settings.standard_model_id
            ).strip()
        if key in ("apex", "max", "creative"):
            return (
                settings.apex_model_id
                or settings.creative_model_id
                or settings.pro_model_id
            ).strip()
        # Core (Qwen3): keep vision sticky whenever the conversation has a room photo!
        if has_photo_context and (settings.creative_model_id or "").strip():
            return settings.creative_model_id.strip()
        return (settings.standard_model_id or "").strip()

    def _build_client(self):
        import boto3

        kwargs: dict[str, Any] = {"region_name": settings.aws_region}
        if settings.aws_access_key_id and settings.aws_secret_access_key:
            kwargs["aws_access_key_id"] = settings.aws_access_key_id.strip()
            kwargs["aws_secret_access_key"] = settings.aws_secret_access_key.strip()
            if settings.aws_session_token and settings.aws_session_token.strip():
                kwargs["aws_session_token"] = settings.aws_session_token.strip()
        return boto3.client("bedrock-runtime", **kwargs)

    def _load_image_block(
        self, storage_key: str, mime_type: str = "image/jpeg", max_side: int = 1024
    ) -> dict[str, Any] | None:
        try:
            raw_bytes = storage_service.read_bytes(storage_key)
            try:
                raw_bytes = normalize_image_for_bedrock(raw_bytes, max_side=max_side)
                img_fmt = "jpeg"
            except Exception:
                img_fmt = _format_from_mime(mime_type)
            return {
                "image": {
                    "format": img_fmt,
                    "source": {"bytes": raw_bytes},
                }
            }
        except Exception as exc:
            logger.warning("Skipping image %s: %s", storage_key, exc)
            return None

    def _build_converse_messages(
        self,
        prompt: str,
        history: list[dict[str, Any]] | None,
        attachments: list[dict[str, str]] | None,
        prior_photo_key: str | None = None,
    ) -> list[dict[str, Any]]:
        converse_msgs: list[dict[str, Any]] = []
        for item in (history or [])[-12:]:
            role = item.get("role", "user")
            if role not in ("user", "assistant"):
                continue
            text = (item.get("content") or "").strip()
            if not text:
                continue
            if not converse_msgs and role != "user":
                continue
            if converse_msgs and converse_msgs[-1]["role"] == role:
                converse_msgs[-1]["content"].append({"text": text})
            else:
                converse_msgs.append({"role": role, "content": [{"text": text}]})

        current_blocks: list[dict[str, Any]] = []
        if attachments:
            for att in attachments[:4]:
                blk = self._load_image_block(
                    att["storage_key"], att.get("mime_type", "image/jpeg"), max_side=1024
                )
                if blk:
                    current_blocks.append(blk)
        elif prior_photo_key:
            # Sticky vision: re-attach compact latest room photo so Turn 2+ never goes blind
            blk = self._load_image_block(prior_photo_key, "image/jpeg", max_side=768)
            if blk:
                current_blocks.append(blk)

        current_blocks.append({"text": prompt})
        if converse_msgs and converse_msgs[-1]["role"] == "user":
            converse_msgs[-1]["content"].extend(current_blocks)
        else:
            converse_msgs.append({"role": "user", "content": current_blocks})
        return converse_msgs

    def generate_reply(
        self,
        prompt: str,
        model_profile_key: str,
        enabled_plugins: list[str],
        history: list[dict[str, Any]] | None = None,
        attachments: list[dict[str, str]] | None = None,
        catalog_products: list[dict[str, Any]] | None = None,
        catalog_professionals: list[dict[str, Any]] | None = None,
        has_prior_photo: bool = False,
        prior_photo_key: str | None = None,
        room_context: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        # Capture explicit L×W dimensions typed directly by the user immediately
        working_ctx = merge_room_context(room_context, extract_user_dimensions(prompt))
        has_photo = bool(attachments or has_prior_photo or prior_photo_key)

        model_id = self._resolve_model_id(
            model_profile_key, has_photo_context=has_photo
        )
        if not model_id:
            return {
                "content": "This assistant tier is not configured on the server yet.",
                "content_type": "text",
                "metadata_json": {
                    "is_mock": False,
                    "error": "missing_model_id",
                    "room_context": working_ctx,
                },
            }

        system_parts = [CHAUKATH_SYSTEM_PROMPT]
        if enabled_plugins:
            system_parts.append(f"Active user capabilities: {', '.join(enabled_plugins)}.")
        system_parts.append(
            f"ROOM PHOTO PRESENT: {'YES — a photo of the user room is attached to this turn. Call `generate_room_design` whenever the user wants a visual update or mockup.' if has_photo else 'NO — ask politely for a room photo before calling `generate_room_design`.'}"
        )
        if working_ctx:
            system_parts.append(
                "CURRENT ROOM STATE:\n" + json.dumps(working_ctx, ensure_ascii=False)
            )
        system_parts.append(
            f"LIVE CATALOG SIZE: {len(catalog_products or [])} active product(s), {len(catalog_professionals or [])} professional(s)."
        )

        norm_tier = (model_profile_key or "standard").strip().lower()
        max_tok = (
            2600
            if norm_tier in ("apex", "max", "creative")
            else (1800 if norm_tier in ("pro", "advanced") else 1200)
        )
        temp = 0.25 if norm_tier in ("apex", "max", "creative") else 0.15

        messages = self._build_converse_messages(
            prompt, history, attachments, prior_photo_key=prior_photo_key
        )

        matched_products: list[dict[str, Any]] = []
        matched_pros: list[dict[str, Any]] = []
        cost_breakdown: dict[str, Any] | None = None
        render_params: dict[str, Any] = {
            "should_generate_designs": False,
            "preserve_structure": True,
            "design_prompt": "",
            "image_edit_mode": "redesign",
            "search_prompt": "",
            "negative_prompt": "",
            "control_strength": 0.84,
        }
        total_in_tok = 0
        total_out_tok = 0
        final_text_parts: list[str] = []
        tools_called: list[str] = []

        try:
            client = self._build_client()
            system_blocks = [{"text": "\n\n".join(system_parts)}]

            # Bounded native tool-calling loop (up to 3 rounds)
            for _round in range(3):
                response = client.converse(
                    modelId=model_id,
                    system=system_blocks,
                    messages=messages,
                    toolConfig=CHAUKATH_TOOL_CONFIG,
                    inferenceConfig={
                        "maxTokens": max_tok,
                        "temperature": temp,
                    },
                )
                usage = response.get("usage") or {}
                total_in_tok += int(usage.get("inputTokens") or 0)
                total_out_tok += int(usage.get("outputTokens") or 0)

                out_msg = response.get("output", {}).get("message", {})
                content_blocks = out_msg.get("content", []) or []
                stop_reason = response.get("stopReason", "end_turn")

                tool_uses = []
                for b in content_blocks:
                    if not isinstance(b, dict):
                        continue
                    if "text" in b and str(b["text"]).strip():
                        txt = _THINK_RE.sub("", str(b["text"])).strip()
                        if txt:
                            final_text_parts.append(txt)
                    elif "toolUse" in b:
                        tool_uses.append(b["toolUse"])

                if stop_reason != "tool_use" or not tool_uses:
                    break

                # Append assistant's toolUse message verbatim for Bedrock protocol compliance
                messages.append({"role": "assistant", "content": content_blocks})
                tool_results: list[dict[str, Any]] = []

                for tu in tool_uses:
                    tu_id = tu["toolUseId"]
                    tu_name = tu["name"]
                    tu_input = tu.get("input") or {}
                    tools_called.append(tu_name)
                    res_payload: dict[str, Any]

                    if tu_name == "generate_room_design":
                        if has_photo:
                            render_params = build_visual_render_params(
                                tu_input, working_ctx
                            )
                            res_payload = {
                                "status": "queued_for_render",
                                "mode": render_params["image_edit_mode"],
                                "note": "The mockup image will be rendered immediately and attached to your reply.",
                            }
                        else:
                            res_payload = {
                                "status": "missing_photo",
                                "note": "No room photo uploaded yet. Ask the user for a room photo.",
                            }
                    elif tu_name == "search_catalog":
                        res_payload, prods = run_search_catalog(
                            tu_input, catalog_products or [], working_ctx
                        )
                        for p in prods:
                            if all(x["id"] != p["id"] for x in matched_products):
                                matched_products.append(p)
                    elif tu_name == "find_professionals":
                        res_payload, pros = run_find_professionals(
                            tu_input, catalog_professionals or []
                        )
                        for pro in pros:
                            if all(x["id"] != pro["id"] for x in matched_pros):
                                matched_pros.append(pro)
                    elif tu_name == "save_room_details":
                        working_ctx = merge_room_context(working_ctx, tu_input)
                        res_payload = {
                            "status": "saved",
                            "room_context": working_ctx,
                        }
                    elif tu_name == "estimate_budget":
                        cb = run_estimate_budget(tu_input)
                        if cb:
                            cost_breakdown = cb
                            res_payload = {"status": "shown", "total_max": cb.get("total_max")}
                        else:
                            res_payload = {"status": "invalid_items"}
                    else:
                        res_payload = {"status": "unknown_tool"}

                    tool_results.append(
                        {
                            "toolResult": {
                                "toolUseId": tu_id,
                                "content": [{"json": res_payload}],
                            }
                        }
                    )

                messages.append({"role": "user", "content": tool_results})

            updated_ctx = compute_room_areas(working_ctx)
            # Use the final clean assistant explanation (avoid duplicating earlier round filler)
            reply_text = (
                final_text_parts[-1].strip()
                if final_text_parts
                else (
                    "Here's an updated concept mockup based on your room photo."
                    if render_params["should_generate_designs"]
                    else "Got it — tell me what you'd like to adjust next."
                )
            )

            content_type = _determine_content_type(
                has_designs=False,
                has_products=bool(matched_products),
                has_pros=bool(matched_pros),
                has_cost=cost_breakdown is not None,
            )
            return {
                "content": reply_text,
                "content_type": content_type,
                "metadata_json": {
                    "is_mock": False,
                    "provider": "bedrock",
                    "model_profile_key": model_profile_key,
                    "model_id": model_id,
                    "enabled_plugins": enabled_plugins,
                    "tools_called": tools_called,
                    "usage": {
                        "inputTokens": total_in_tok,
                        "outputTokens": total_out_tok,
                    },
                    "suggestions": _build_default_suggestions(
                        updated_ctx,
                        has_photo,
                        bool(render_params["should_generate_designs"]),
                    ),
                    "products": matched_products,
                    "professionals": matched_pros,
                    "designs": [],
                    "room_context": updated_ctx,
                    "cost_breakdown": cost_breakdown,
                    **render_params,
                },
            }
        except Exception as exc:
            logger.exception("Bedrock tool-calling orchestration failed")
            raise RuntimeError(f"AWS Bedrock call failed: {exc}") from exc


def get_ai_orchestrator():
    if settings.ai_provider.strip().lower() == "bedrock":
        return BedrockAIOrchestrator()
    return MockAIOrchestrator()
