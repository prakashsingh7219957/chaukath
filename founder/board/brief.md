# Board Brief — Chaukath (India)

Read `founder/idea.md` carefully before writing your memo.

## Product Built Today (Real State, Zero Hype)
- **Working Android APK + FastAPI + PostgreSQL + AWS Bedrock (`us-east-2`):**
  - Phone + OTP login (currently `OTP_MODE=dev`).
  - AI-first chat home screen with **Qwen3-VL** photo understanding, **fresh-chat launch**, **6-step Spotlight Guided Tour**, and **3-step Visual Room Spec Wizard** (L×W×H, tile-counting tip, doors/windows count, full-wall photo).
  - Anti-hallucination rendering: positive-only prompt sanitizer, `replace` (single item) vs `redesign` (full corner), original-photo anchor, **drag-to-compare Before/After slider**.
  - **Exact lighting-preserving `#RRGGBB` wall paint preview** (`Pillow` luminance tint, <0.5s, ₹0 AI cost) + **brush-mask Object Erase & Inpaint** (active Bedrock Stability profiles).
  - **3D Room Scan & Preview:** Android Kotlin native ARCore capability/Depth check + `ArMeasureActivity.kt` corner-tap distance tool + pure-Flutter 60fps orbitable 3D room & floor plan with confirmed vs. assumed walls and **real-scale furniture placement + collision warnings**.
  - **Provider Onboarding:** Furniture, Carpets, Paints, Lighting, Décor, Materials + Professionals (`pending_review`, `is_verified=False` default), required `width_cm × depth_cm` or `coverage_sqft`, `#RRGGBB` hex swatches, product photo upload, stock/warranty/MOQ, **bulk CSV import**, city/service-area filtering, side-by-side **Quote Comparison**, and `X-Admin-Key`-gated verification API.
  - **NOT yet connected:** live SMS/WhatsApp OTP gateway, online payment gateway (UPI/cards/escrow), physical QC/sample-kit ops, live seller catalog (`0` sellers currently onboarded), iOS Xcode/RoomPlan build.

## Verified India Market Facts (Public Sources)
- India home interiors market: **$12.3B–$35B+** depending on scope, growing **12–14% CAGR**; **85%+ unorganized** (local carpenters & contractors).
- Average organized spend: **2BHK ₹3.4L–₹6L** (modular) / **₹7L–₹15L** (full); **3BHK ₹4.5L–₹11L** (modular) / **₹8L–₹18L+** (full); Tier-2 spends avg **~₹3.9L**.
- Competitor commissions & QC:
  - **Pepperfry:** **15–35%** commission; fulfillment-hub QC; 3–7 day defect-only returns; offline Pepperfry Studios for touch-and-feel.
  - **Urban Ladder (Reliance Retail):** **~30%** flat fee + shipping; rigid upfront curation/factory QC; brick-and-mortar experience centers.
  - **Livspace / HomeLane / Asian Paints Beautiful Homes:** turnkey experience centers + proprietary 3D + cyclic factory tests; **#1 public customer complaint is post-sales PM unresponsiveness, delays, modular limits & warranty snag friction.**
- AI-only global apps (**ReimagineHome, Collov, Spacely, IKEA Kreativ**): suffer from "ghost products" (unbuyable AI renders), paint shade distortion, missing hidden walls, and zero local execution.
- Most Indian Android phones do **NOT** have hardware LiDAR.

## Founder's Explicit Concerns to Address Head-On
1. **Retail seller onboarding & QC** without owning warehouses.
2. **High-investment "touch, feel & inspect" friction** in India (sofas, solid wood, carpets, paints).
3. **India scalability:** disintermediation/offline leakage, ~85% unorganized carpenter habit, unit economics, trust & warranty.

Write a blunt, honest, framework-strict memo. Do not flatter the founder.
