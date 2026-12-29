# Operations Plan — Chaukath (India, Zero-Warehouse QC Model)

> Directly answers the founder's #1 concern: **"How do we onboard fragmented retail sellers AND control quality without owning warehouses?"**

## 1. The Zero-Warehouse QC Playbook (How Urban Ladder / Livspace Quality Works Asset-Light)
**NEVER rely on open self-serve CSV uploads at launch.** Do this for the first **25–30 stores** in **1 metro cluster** (e.g., East/South Bengaluru):

### A. 4-Gate Seller Onboarding Checklist (Field Coordinator Visits Store)
1. **Identity & Legal:** GST certificate, physical showroom address check, active Google Maps reviews (`≥ 4.2★`, ≥ 25 reviews), signed **Chaukath Price-Parity & Escrow SLA**.
2. **Physical Audit of Hero SKUs (10–20 SKUs/store max at launch!):** Coordinator **personally** tapes `width × depth × height cm`, photographs natural-light finish, logs **foam density (e.g. 40D HR vs 28D)**, **wood type (solid Sheesham vs MDF/rubberwood)**, and collects physical **fabric/laminate swatch cuttings** for the Swatch Box!
3. **Price-Parity & Holdback Rule:** Same or lower price as walk-in showroom; **seller agrees to 30% 14-day escrow holdback** + **mandatory replacement on spec mismatch**.
4. **Only THEN** flip `is_verified = True` via `X-Admin-Key` API (`pending_review` stays visible until audited!).

### B. 3-Checkpoint Order QC (Before Money Moves!)
1. **Order Lock:** Buyer places order into **escrow** (UPI/Razorpay Route / Nodal escrow — confirm RBI guidelines with CA/lawyer).
2. **Pre-Dispatch Video Proof (Gate to release 70%):** Seller records a **30-second uncut video** showing: tape measure on width/depth, fabric/finish close-up, corner joints, packaging foam corners, and buyer order code written on paper. Coordinator approves in < 2 hrs!
3. **Delivery Snag Check (Gate to release final 30% after 14 days):** Buyer inspects on delivery, uploads 2 photos inside app Milestones/Snags, checks wobbling/scratches/color. **Any mismatch freezes the 30% automatically** until fixed!

### C. Solving the "Touch, Feel & Inspect" Problem
1. **Home Swatch Box (₹499 refundable):** Couriered within 24 hrs containing **3–5 curated fabric/wood/laminate/paint chips** matched to the buyer's exact room chat.
2. **Escrowed Showroom Visit:** Buyer books a timed visit to the vetted partner store via Chaukath app → **store QR check-in** tracks the attribution → **direct-order warranty & 1-yr snag fix apply ONLY to Chaukath-escrowed receipts**.

## 2. Lean Day-One Team (1 City Cluster)
- **Founder:** Product, partner negotiation, society tie-ups, escalations.
- **2 × Field Onboarding / QC Coordinators (₹35,000/mo each):** Showroom audits, SKU measuring/photos, swatch-box packing, pre-dispatch video QC reviews, snag visits.
- **Logistics Partner:** Local on-demand (Porter / Shadowfax / partner's own tempo — **no warehouse lease**).

## 3. Core Tech Stack & External Services Needed
- **Payments/Escrow:** Razorpay Route / Cashfree Split Payments (~2% GMV; confirm nodal/escrow compliance with CA).
- **SMS/WhatsApp OTP:** MSG91 or Fast2SMS (replace `OTP_MODE=dev`; zero AWS SNS needed).
- **AI:** AWS Bedrock only (strict rule honored).
- **Accounting:** Zoho Books / Tally + GSTTCS/TDS compliance (Indian e-commerce operators have **Section 194-O TDS / GST TCS** obligations — **confirm with CA before going live**).

## 4. Top Risk Register
| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| **Offline UPI leakage after showroom visit** | **Very High** | **Critical** | Direct-price parity + Chaukath-only 30% escrow hold & 1-yr snag warranty + QR-tracked showroom rewards |
| **Seller ships lower foam / scratched wood** | High | Critical | Uncut 30s tape-measure QC video BEFORE 70% release + 30% holdback clawback |
| **Transit damage on sofas/mirrors** | High | High | Mandatory corner-guard video check + 48-hr replacement SLA + transit insurance option |
| **Buyer dislikes color in real daylight** | Medium | High | Exact `#RRGGBB` paint tint + physical swatch card warning before ordering |
| **Low-tech seller refuses app/CSV** | Very High | Medium | Coordinator photographs & enters SKUs for them via ops tablet/sheet |
| **AWS Bedrock bill spike from free browsers** | Medium | Medium | Rate-limit free AI renders (e.g. 3 free renders/phone/day + invite code) |
