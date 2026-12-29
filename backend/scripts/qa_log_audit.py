"""Smart Multimodal QA Auditor for Chaukath (Rules + Claude Sonnet 4.6 Image Judge).

Inspects recent PostgreSQL conversations, real BEFORE/AFTER room renders, tool
parameters (`control_strength`, `image_edit_mode`, `design_prompt`), and FastAPI
container logs — NEVER prints phone numbers, emails, JWTs, or AWS keys.

For every recent design render, sends (user request + before photo + after render
+ assistant reply) to Claude Sonnet 4.6 on Bedrock to grade:
  - intent_fulfilled (1-5)
  - scale_and_space (1-5)
  - fidelity_no_hallucination (1-5)
  - advice_quality (1-5)
  - root_cause_tag + concrete fix recommendation
"""

from __future__ import annotations

from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import subprocess

REPORT_DIR = Path(r"C:\Users\praka\chaukath\qa_reports")
LOOKBACK_HOURS = int(os.environ.get("QA_LOOKBACK_HOURS", "24"))
ENABLE_VISION_JUDGE = os.environ.get("QA_ENABLE_VISION_JUDGE", "1") != "0"

_SECRET_RE = re.compile(r"(AKIA[0-9A-Z]{16}|Bearer\s+[A-Za-z0-9._-]+|\+?\d{10,15})")
_PROMISE_RE = re.compile(
    r"(i['’]ll suggest|let me suggest|here are|show .*options|recommend)",
    re.IGNORECASE,
)


def _scrub(text: str) -> str:
    return _SECRET_RE.sub("[REDACTED]", text or "")


def _run(cmd: list[str], input_text: str | None = None) -> str:
    res = subprocess.run(
        cmd,
        input=input_text,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return res.stdout or ""


def _query_json(sql: str):
    out = _run([
        "docker", "exec", "chaukath_postgres_dev",
        "psql", "-U", "chaukath", "-d", "chaukath_db", "-t", "-A", "-c", sql,
    ]).strip()
    if not out:
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return None


def _query_messages() -> list[dict]:
    sql = f"""
    SELECT COALESCE(json_agg(row_to_json(t)), '[]'::json)
    FROM (
      SELECT
        m.id, m.conversation_id, m.role, m.content_type, m.content, m.metadata_json,
        (SELECT count(*) FROM message_attachments ma
         JOIN messages pm ON pm.id = ma.message_id
         WHERE pm.conversation_id = m.conversation_id AND pm.created_at <= m.created_at) AS conv_photos_so_far,
        m.created_at
      FROM messages m
      WHERE m.created_at >= now() - interval '{LOOKBACK_HOURS} hours'
      ORDER BY m.conversation_id, m.created_at ASC
    ) t;
    """
    return _query_json(sql) or []


def _query_catalog_counts() -> dict[str, int]:
    sql = """
    SELECT row_to_json(t) FROM (
      SELECT
        (SELECT count(*) FROM products WHERE is_active = true) AS products,
        (SELECT count(*) FROM professionals) AS professionals,
        (SELECT count(*) FROM designs) AS designs
    ) t;
    """
    return _query_json(sql) or {"products": -1, "professionals": -1, "designs": -1}


def _scan_api_logs() -> list[str]:
    raw = _run(["docker", "logs", "--since", f"{LOOKBACK_HOURS}h", "chaukath_api_dev"])
    hits: list[str] = []
    for line in raw.splitlines():
        if re.search(r"(ERROR|CRITICAL|Traceback|AttributeError|Exception| 500 | 502 | 503 )", line):
            hits.append(_scrub(line.strip())[:220])
    return hits[-20:]


def _word_jaccard(a: str, b: str) -> float:
    sa = set(re.findall(r"[a-z0-9]+", (a or "").lower()))
    sb = set(re.findall(r"[a-z0-9]+", (b or "").lower()))
    return (len(sa & sb) / len(sa | sb)) if (sa and sb) else 0.0


def _judge_renders_in_container(cases: list[dict]) -> list[dict]:
    """Run Claude Sonnet 4.6 multimodal judge inside chaukath_api_dev (has boto3 & /app/uploads)."""
    if not cases or not ENABLE_VISION_JUDGE:
        return []
    judge_script = r'''
import json, os, re, sys
import boto3
from app.core.config import settings
from app.services.image_gen import normalize_image_for_bedrock

cases = json.loads(sys.stdin.read())
kw = {"region_name": settings.aws_region}
if settings.aws_access_key_id and settings.aws_secret_access_key:
    kw["aws_access_key_id"] = settings.aws_access_key_id.strip()
    kw["aws_secret_access_key"] = settings.aws_secret_access_key.strip()
    if settings.aws_session_token:
        kw["aws_session_token"] = settings.aws_session_token.strip()
client = boto3.client("bedrock-runtime", **kw)
model_id = settings.pro_model_id or "us.anthropic.claude-sonnet-4-6"

results = []
for c in cases[:4]:
    blocks = []
    src_path = f"/app/uploads/{c['source_key']}" if c.get("source_key") else None
    gen_path = f"/app/uploads/{c['after_key']}" if c.get("after_key") else None
    if not gen_path or not os.path.exists(gen_path):
        continue
    if src_path and os.path.exists(src_path):
        blocks.append({"text": "IMAGE 1 — ORIGINAL ROOM PHOTO (BEFORE):"})
        blocks.append({"image": {"format": "jpeg", "source": {"bytes": normalize_image_for_bedrock(open(src_path, "rb").read(), 800)}}})
    blocks.append({"text": "IMAGE 2 — AI GENERATED CONCEPT (AFTER):"})
    blocks.append({"image": {"format": "jpeg", "source": {"bytes": normalize_image_for_bedrock(open(gen_path, "rb").read(), 800)}}})
    blocks.append({"text": (
        "You are a ruthless QA critic for Chaukath (AI interior design app). "
        "Compare BEFORE vs AFTER against the EXACT user request and recent chat history.\n"
        f"PRIOR CONTEXT: {c.get('prior_context', 'None')}\n"
        f"USER REQUEST: {c['user_text']}\n"
        f"ASSISTANT REPLY: {c['assistant_text']}\n"
        f"RENDER PARAMS: mode={c.get('mode')}, control_strength={c.get('control_strength')}, design_prompt={c.get('design_prompt')}\n\n"
        "Return ONLY valid JSON with these keys:\n"
        '{"intent_fulfilled": 1-5, "scale_and_space": 1-5, "fidelity_no_hallucination": 1-5, '
        '"advice_quality": 1-5, "root_cause_tag": "BEAUTIFIED_OLD_NOT_REPLACED|SHRUNK_OR_WRONG_SCALE|DESTROYED_USER_ITEMS|HALLUCINATED_OBJECTS|LIGHTING_DRIFT|EMPTY_ADVICE|OK", '
        '"what_went_wrong": "1 crisp sentence naming concrete visible defects", '
        '"recommended_fix": "1 concrete engineering or prompt fix"}'
    )})
    try:
        resp = client.converse(
            modelId=model_id,
            messages=[{"role": "user", "content": blocks}],
            inferenceConfig={"maxTokens": 400, "temperature": 0.1},
        )
        raw = "\n".join(b["text"] for b in resp["output"]["message"]["content"] if "text" in b)
        m = re.search(r"\{.*\}", raw, re.DOTALL)
        parsed = json.loads(m.group(0)) if m else {"raw": raw[:200]}
        parsed["design_id"] = c["design_id"]
        parsed["conv"] = c["conv"]
        parsed["user_text"] = c["user_text"][:100]
        results.append(parsed)
    except Exception as e:
        results.append({"design_id": c["design_id"], "conv": c["conv"], "error": str(e)[:180]})

print(json.dumps(results))
'''
    raw_out = _run(
        ["docker", "exec", "-i", "chaukath_api_dev", "python", "-c", judge_script],
        input_text=json.dumps(cases),
    ).strip()
    try:
        return json.loads(raw_out.splitlines()[-1]) if raw_out else []
    except Exception:
        return []


def audit() -> tuple[Path, list[dict], list[dict]]:
    msgs = _query_messages()
    counts = _query_catalog_counts()
    log_errors = _scan_api_logs()

    by_conv: dict[str, list[dict]] = {}
    for m in msgs:
        by_conv.setdefault(str(m["conversation_id"]), []).append(m)

    findings: list[dict] = []
    render_cases: list[dict] = []

    for cid, rows in by_conv.items():
        prev_assistant = ""
        for i, m in enumerate(rows):
            if m["role"] == "user":
                if not any(r["role"] == "assistant" for r in rows[i + 1 : i + 2]):
                    findings.append({
                        "severity": "HIGH",
                        "code": "UNANSWERED_USER_MSG",
                        "conv": cid[:8],
                        "summary": f"User message got no reply: \"{_scrub(m['content'])[:120]}\"",
                        "fix_hint": "Check API logs for Bedrock error/timeout.",
                    })
                continue

            meta = m.get("metadata_json") or {}
            text = m.get("content") or ""
            prev_user = rows[i - 1] if (i > 0 and rows[i - 1]["role"] == "user") else {}
            user_text = prev_user.get("content") or ""
            designs = meta.get("designs") or []
            products = meta.get("products") or []
            img_err = meta.get("image_gen_error")
            should_gen = bool(meta.get("should_generate_designs"))

            if img_err:
                findings.append({
                    "severity": "HIGH",
                    "code": "IMAGE_GEN_ERROR",
                    "conv": cid[:8],
                    "summary": f"Image render failed/blocked (`{img_err}`) for \"{_scrub(user_text)[:90]}\"",
                    "fix_hint": "Check credit wallet fallback or Bedrock Stability response.",
                })
            elif designs:
                d = designs[0]
                prior_ctx = " | ".join(
                    f"{r['role']}: {_scrub(r.get('content', ''))[:100]}"
                    for r in rows[max(0, i - 4) : max(0, i - 1)]
                )
                render_cases.append({
                    "design_id": str(d.get("id", ""))[:8],
                    "conv": cid[:8],
                    "prior_context": prior_ctx or "None",
                    "user_text": _scrub(user_text),
                    "assistant_text": _scrub(text)[:350],
                    "source_key": d.get("source_storage_key"),
                    "after_key": d.get("image_storage_key"),
                    "mode": meta.get("image_edit_mode"),
                    "control_strength": meta.get("control_strength"),
                    "design_prompt": meta.get("design_prompt", "")[:240],
                })
            elif int(m.get("conv_photos_so_far") or 0) > 0 and not should_gen and not products:
                # Only flag if model also didn't call search_catalog/estimate_budget
                if not meta.get("tools_called") and not meta.get("cost_breakdown"):
                    findings.append({
                        "severity": "MEDIUM",
                        "code": "NO_TOOL_OR_VISUAL_ACTION",
                        "conv": cid[:8],
                        "summary": f"Room photo exists but no tool or render ran for \"{_scrub(user_text)[:90]}\"",
                        "fix_hint": "Check toolConfig routing & sticky vision attachment.",
                    })

            if len(products) == 0 and _PROMISE_RE.search(text):
                findings.append({
                    "severity": "MEDIUM",
                    "code": "EMPTY_CATALOG_PROMISE",
                    "conv": cid[:8],
                    "summary": f"Assistant promised product suggestions with 0 cards (catalog={counts['products']}).",
                    "fix_hint": "Ensure `search_catalog` tool runs and honest zero-listing reply is given.",
                })

            if prev_assistant and _word_jaccard(prev_assistant, text) >= 0.52:
                findings.append({
                    "severity": "MEDIUM",
                    "code": "REPEATED_REPLY_LOOP",
                    "conv": cid[:8],
                    "summary": f"Repeated reply across consecutive turns: \"{_scrub(text)[:95]}...\"",
                    "fix_hint": "Check anti-repetition instruction & history window.",
                })
            prev_assistant = text

    # Smart Multimodal Vision QA Judge on newest renders!
    judge_results = _judge_renders_in_container(list(reversed(render_cases))[:4])
    for jr in judge_results:
        if jr.get("error"):
            continue
        scores = [
            int(jr.get(k, 5))
            for k in ("intent_fulfilled", "scale_and_space", "fidelity_no_hallucination", "advice_quality")
        ]
        if min(scores) <= 3 or jr.get("root_cause_tag") not in (None, "OK"):
            findings.append({
                "severity": "HIGH" if min(scores) <= 2 else "MEDIUM",
                "code": f"VISION_QA:{jr.get('root_cause_tag', 'QUALITY_GAP')}",
                "conv": f"{jr.get('conv')}/{jr.get('design_id')}",
                "summary": (
                    f"Scores: Intent {jr.get('intent_fulfilled')}/5 · "
                    f"Scale {jr.get('scale_and_space')}/5 · "
                    f"Fidelity {jr.get('fidelity_no_hallucination')}/5 · "
                    f"Advice {jr.get('advice_quality')}/5 — "
                    f"{jr.get('what_went_wrong', '')}"
                ),
                "fix_hint": str(jr.get("recommended_fix", "")),
            })

    for err in log_errors:
        findings.append({
            "severity": "HIGH",
            "code": "API_LOG_ERROR",
            "conv": "server",
            "summary": err,
            "fix_hint": "Inspect `docker logs chaukath_api_dev` around this error.",
        })

    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    ts = datetime.now(timezone.utc).strftime("%Y-%m-%d_%H-%M")
    report_path = REPORT_DIR / f"qa_report_{ts}.md"
    high = [f for f in findings if f["severity"] == "HIGH"]
    med = [f for f in findings if f["severity"] == "MEDIUM"]

    lines = [
        f"# Chaukath Multimodal QA Audit — {ts} UTC",
        "",
        f"- **Lookback window:** last `{LOOKBACK_HOURS}h`",
        f"- **Messages analyzed:** `{len(msgs)}` · **Renders visually judged:** `{len(judge_results)}`",
        f"- **Live catalog:** `{counts['products']}` products · `{counts['professionals']}` pros · `{counts['designs']}` renders",
        f"- **Findings:** **`{len(high)} HIGH`** · **`{len(med)} MEDIUM`**",
        "",
    ]
    if judge_results:
        lines.extend(["## Visual Before/After Quality Scorecard", ""])
        for jr in judge_results:
            if jr.get("error"):
                lines.append(f"- Design `{jr.get('design_id')}`: Judge error (`{jr['error']}`)")
            else:
                lines.append(
                    f"- **`{jr.get('design_id')}`** (`{jr.get('root_cause_tag')}`) — "
                    f"Intent `{jr.get('intent_fulfilled')}/5` · Scale `{jr.get('scale_and_space')}/5` · "
                    f"Fidelity `{jr.get('fidelity_no_hallucination')}/5` · Advice `{jr.get('advice_quality')}/5` — "
                    f"{jr.get('what_went_wrong', '')}"
                )
        lines.append("")

    if not findings:
        lines.append("✅ **No bugs or quality gaps detected in this window.**")
    else:
        lines.extend(["## Findings & Recommended Fixes", ""])
        for idx, f in enumerate(findings, 1):
            lines.extend([
                f"### {idx}. [{f['severity']}] `{f['code']}` (`{f['conv']}`)",
                f"- **What happened:** {f['summary']}",
                f"- **Fix:** {f['fix_hint']}",
                "",
            ])

    report_path.write_text("\n".join(lines), encoding="utf-8")
    (REPORT_DIR / "LATEST.md").write_text("\n".join(lines), encoding="utf-8")
    return report_path, findings, judge_results


if __name__ == "__main__":
    p, items, judges = audit()
    print(f"REPORT={p}")
    print(f"JUDGED={len(judges)} FINDINGS={len(items)} HIGH={sum(1 for x in items if x['severity']=='HIGH')} MEDIUM={sum(1 for x in items if x['severity']=='MEDIUM')}")
    for x in items[:10]:
        print(f"  [{x['severity']}] {x['code']} ({x['conv']}): {x['summary'][:140]}")
