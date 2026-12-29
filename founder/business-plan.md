# Chaukath · Business plan

**Verdict: Not yet**

- ✓ Each completed room order (₹40k GMV) earns $1760.00 before fixed costs (44% contribution).
- ✗ Year 1 operating LOSS: $506,400.
- ✓ Break-even is 3 completed room order (₹40k GMV)s a day against a capacity of 6.0.
- ✓ 8 of 20 simulated buyers buy (40%, the bar is 25%).

| key number | |
| --- | ---: |
| Price | $4000.00 a completed room order (₹40k GMV) |
| Profit margin at plan | 13% per completed room order (₹40k GMV) |
| Break-even | 3 completed room order (₹40k GMV)s a day |
| Year 1 operating profit | $-506,400 |
| Startup spend | $200,000 |
| Cash needed before it pays for itself | $856,160 |
| Startup money earned back | not in year 1 |
| Buyer panel | 8 buy · 12 pass |

## The idea

- What it is: AI-first conversational home design and local multi-seller marketplace app for India ("From Inspiration to Reality") — turning a user's room photo + exact dimensions into photorealistic Before/After edits, exact paint-shade previews, 3D fit-checked layouts, real local retail seller products (furniture, carpets, paints), and vetted local execution pros (carpenters, painters, electricians, designers).
- Who it is for: Indian urban homeowners and renters (Tier-1 metros like Bengaluru, Delhi-NCR, Mumbai, Hyderabad, and growing Tier-2 cities) furnishing or refreshing a 2BHK/3BHK flat who want clarity on fit, cost, and trusted execution — without blindly buying high-ticket items online or dealing with disorganized carpenters.
- What it sells, at what price: Free AI room planning for homeowners; revenue from **marketplace commission / assisted-order facilitation fee** (proposed **10% blended take rate on an average ₹40,000 single-room order = ₹4,000 revenue per completed room transaction**, vs. Pepperfry 15–35% and Urban Ladder ~30%) plus optional paid **Sample Kit + Showroom Visit / Verification Pass (₹499–₹999 refundable against purchase)** and future seller subscriptions.
- Where and how: Mobile-first Flutter app (Android live APK, iOS RoomPlan stub ready) + FastAPI/PostgreSQL + AWS Bedrock (`Qwen3`, `Qwen3-VL`, Stability `control-structure`/`search-replace`/`erase`/`inpaint`). Launching city-by-city in India (starting hyperlocal in **one metro cluster** before expanding). Chaukath **does NOT own warehouses or inventory**; connects buyers directly to vetted local retail stores and pros.
- Budget and constraints: Bootstrapped/early founder stage; **strict AWS Bedrock-only** cloud rule (local Docker storage/PostgreSQL now, no S3/Cognito/RDS/SNS without approval); **OTP_MODE=dev** (SMS gateway not yet connected); **payment gateway not yet connected**; **0 verified live sellers currently in DB** (admin verification API built, awaiting `ADMIN_API_KEY` + real onboarding ops).
- Founder's core concerns to pressure-test:
  1. **Retail seller onboarding & quality control (QC):** How to vet and control quality across fragmented local furniture, carpet, and paint retailers without owning warehouses or inventory.
  2. **High-investment "touch, feel & inspect" friction:** Indian buyers hesitate to spend ₹30,000–₹15,00,000 on sofas, wood finishes, carpets, or paint purely from a phone screen — they want to touch, sit, inspect finish, and trust long-term durability before committing.
  3. **Scalability specifically in India:** Unit economics, unorganized carpenter competition (~85%+ of market), Android-majority (no LiDAR) devices, reverse-logistics economics, and leakage (buyers meeting a seller on Chaukath and transacting offline to dodge commission).

## Summary

Chaukath is an AI-first conversational home design and local multi-seller marketplace for India — turning a homeowner's room photo into grounded Before/After previews, exact lighting-preserved `#RRGGBB` paint checks, fit-checked local showroom products, and milestone-protected execution without owning warehouses.

- **Computed Business Plan Verdict (base 10% take rate):** **`NOT YET`** — Year 1 loses **`-₹5,06,400`** (`-₹7,06,400` after `₹2,00,000` startup), needing **`₹8,56,160`** cash to survive; **HOWEVER**, raising the blended take rate from **10% → 15%** (still below Pepperfry's 15–35% & Urban Ladder's ~30%) flips Year 1 to **`+₹9,63,600`** profit with **Month 10 payback** and **2 orders/day break-even**.
- **Board Verdict:** `2 FUND IF · 1 PASS` (**Avg `3.7 / 10`**) — all three lenses flagged **offline showroom leakage**, **uncontrolled seller QC without hubs/escrow**, **10% margin insufficiency**, and **feature bloat** as killers.
- **Consumer Panel (`20` simulated Indian buyers):** **`8 buy · 12 pass (40%)`** — strong pull from **Time-poor IT couples (75%)**, **Touch-and-feel skeptics (67% — liked swatch pass!)**, and **Budget renters (60%)**; **0%** from carpenter loyalists & deal hunters; **12/12 passes cited `trust`** (accountability, physical inspection, warranty).
- **Biggest Risk:** High-ticket buyers touch the sofa at a local store, then pay the retailer directly via UPI to dodge the platform fee — or get burned by poor foam/finish with no warehouse/escrow behind Chaukath.
- **What Must Happen This Week:** Stop adding app features. Connect **SMS OTP + Escrow payments**, move **B2B onboarding out of the consumer app**, and **personally audit 15 local showrooms** in **1 Bengaluru/NCR corridor** (offering a **₹499 refundable Swatch Box + 70/30 escrow video-QC SLA**).

## What the board said

**Vote: `2 FUND IF · 1 PASS` | Average Score: `3.7 / 10`**
- **Offers lens:** `4/10 | FUND IF` ([offers.md](board/offers.md))
- **Monopoly lens:** `3/10 | PASS` ([monopoly.md](board/monopoly.md))
- **Product lens:** `4/10 | FUND IF` ([product.md](board/product.md))

### Risks Raised by ALL 3 Board Members (Fix First)
1. **Offline disintermediation / leakage at the showroom door:** Sending a buyer to a local shop to touch & feel a ₹40,000 sofa with no escrow, exclusive SKU, or platform-backed warranty gives both buyer & seller a ₹4,000–₹30,000 incentive to settle via UPI offline.
2. **Uncontrolled retail seller QC with zero warehouse / zero hubs:** `0` live sellers today; self-reported specs/stock/hex swatches + no pre-dispatch inspection + no holdback/clawback means Chaukath eats the brand blame for warped wood, poor foam, or delayed deliveries.
3. **10% take rate breaks unit economics:** ₹4,000 gross revenue per ₹40k room order cannot simultaneously fund 2% GMV payment fees (₹800), AI inference (₹450), swatch logistics (₹350), QC/snag reserves (₹600), and CAC.
4. **Scope bloat masking zero real transactions:** Shipping 6 categories, 6 pro trades, B2B CSV onboarding inside the consumer app, 4-wall ARCore, and a 6-step tour before completing **1 real paid order** diffuses focus.

### Merged Board Conditions Checklist
- [ ] Pick **1 hyperlocal beachhead** (one metro corridor, e.g. 2–3 Bengaluru pincodes) and **1–2 hero categories** (e.g., exact-shade wall painting + living-room sofas/rugs) — defer the rest.
- [ ] **Field-onboard 20–30 curated local retailers/pros** personally (do NOT expect shopkeepers to self-serve CSVs).
- [ ] Move seller onboarding out of the consumer app into a lean ops/web flow.
- [ ] Raise blended take rate to **15–20%** (funded by escrow + QC + warranty value stack — still cheaper than Pepperfry 15–35% & Urban Ladder ~30%).
- [ ] **Lock the transaction structurally:** Live UPI/escrow milestone payouts (`30%` holdback released only after pre-dispatch video QC + buyer delivery sign-off) + refundable **Physical Swatch Box** at home / escrowed showroom visit.
- [ ] Prove **100 real paid orders** with `<10%` offline leakage and CAC `<₹1,200` before expanding cities or categories.

### Strongest Version of Chaukath the Board Sees
Not a broad "6-category AI bazaar," but **India's most trustworthy AI-to-Showroom Escrowed Room Makeover** starting in **one Bengaluru/NCR apartment corridor**: *"Upload your room photo → exact lighting-preserved paint & fit-checked real local sofa/rug → free home swatch box / escrowed showroom visit → video-QC'd delivery + milestone-held payout so you never get burned like Livspace or local carpenters."*

## The competition

### 1. Competitor Table
See [competitors.csv](competitors.csv) for structured rows (public sources, verified 2026-12-26).

| Competitor | Type | Typical Ticket / Fee | Touch & Feel | QC Model | Biggest Weakness |
|---|---|---|---|---|---|
| **Livspace** | Direct | ₹3.4L–₹18L+ (2/3BHK) | Experience centers | Factory cyclic tests | Post-sales PM unresponsiveness, delays, non-modular rigidity |
| **HomeLane** | Direct | ₹3.4L–₹15L | Experience centers | Factory CNC modular | Rigid box modules, snag resolution friction |
| **Asian Paints Beautiful Homes** | Direct | ₹3L–₹15L+ | Massive dealer/studio network | Branded paint/vendor SOP | Fragmented execution quality across cities |
| **Pepperfry** | Indirect | ₹8k–₹80k (**15–35%** comm) | Pepperfry Studios | Regional fulfillment hubs | Transit damage, 3–7 day defect-only returns, no room planning |
| **Urban Ladder** | Indirect | ₹12k–₹1.2L (**~30%** fee) | Reliance retail stores | Strict factory/upfront vetting | Limited city reach, closed catalog, higher price |
| **IKEA Kreativ** | Indirect | IKEA SKU prices | Big-box stores (few cities) | IKEA global standards | Closed IKEA-only catalog; requires LiDAR for best scan |
| **ReimagineHome / Collov AI** | Indirect | SaaS sub | None (digital only) | None | "Ghost products", paint shade drift, zero India execution |
| **Dulux Visualizer** | Indirect | Free (leads to dealers) | Dealer tint shops | Brand paint | Paint-only; no furniture/carpentry/budget planning |
| **Local Carpenter + Showroom** | Substitute | 85%+ of India market | Physical wood/fabric inspection | Personal reputation only | No 3D preview, zero warranty, cost overruns & delays |

### 2. Positioning Map (India Reality)
```
              High Execution / Local Trust
                         |
     Local Carpenter     |     Livspace / HomeLane /
     (cheap, messy,      |     Beautiful Homes
      no AI/3D)          |     (expensive, rigid, weak post-sales)
                         |
No AI / Manual ----------+---------- AI-First + Real Fit/Math
                         |
     Pepperfry /         |     [ CHAUKATH TARGET GAP ]
     Urban Ladder        |     (AI + exact room math + local showroom
     (catalog only,      |      touch-and-feel + milestone escrow)
      high 15-35% fee)   |
                         |
               Low Execution / Digital Only
```

### 3. Ranked Customer Complaints (Public Sources)
1. **Render-to-Reality disconnect:** AI/3D shows flawless lighting & custom arches; real flats have uneven walls, ducts, and standard box modules ([ongrid.design](https://ongrid.design), [studiomatrx.org](https://studiomatrx.org)).
2. **Post-sales PM delays & warranty snag friction:** Sales feels great; execution managers disappear and minor issues (hinges, peeling edge bands, seepage) drag on ([trustpilot.com](https://trustpilot.com), [thehomeconsult.com](https://thehomeconsult.com)).
3. **Returns & damage pain on bulky furniture:** 3–7 day defect-only returns, mandatory original packaging, zero "change-of-mind" returns ([pepperfry.com](https://www.pepperfry.com), [livspace.com](https://www.livspace.com)).
4. **Ghost products & distorted paint shades:** AI invents items you can't buy or shifts paint colors under hallucinated daylight ([studiolouinteriors.com](https://studiolouinteriors.com), [decoria.studio](https://decoria.studio)).

### 4. The Gap Chaukath Can Own
**Nobody owns the "AI-Pre-Qualified Local Showroom + Milestone-Protected Execution" bridge for India's 85% unorganized market.**
- Local retail stores (furniture showrooms, rug weavers, paint dealers) already **have** physical inventory, touch-and-feel showrooms, and local delivery — what they lack is **AI visualization, exact room-fit qualification, and trusted online lead flow**.
- Unlike Pepperfry (15–35%) or Livspace (heavy turnkey overhead + rigid factories), Chaukath can act as **assisted-discovery + showroom-booking + milestone-protected execution** at a lighter take rate (~8–12%) — **IF** Chaukath solves quality verification and offline payment leakage.

### 5. Biggest Copycat Threat
- **Asian Paints Beautiful Homes** (already owns paint dealers + visualizer + trust) and **Reliance/Urban Ladder** or **Pepperfry Studios** (already own physical touch-and-feel studios + logistics) could bolt an AI chat layer onto their existing supply chain inside 6–9 months. Chaukath's defense must be **hyperlocal speed, open multi-brand neutrality, and brutal post-sales milestone reliability.**

## The buyer panel

**8 buy · 12 pass** (40% buy) out of 20 simulated buyers. Seed 42, so the same cards can be dealt again.

These are simulated buyers, not customers. Use this to find objections and weak spots, then confirm the big ones with real people before you spend.

### By segment

| group | buyers | buy rate |
| --- | ---: | ---: |
| Budget renter (removable upgrades) | 5 | 60%  (thin) |
| New flat owner (2BHK/3BHK possession) | 8 | 38% |
| Room refresher (living/study/paint) | 7 | 29%  (thin) |

### By buying behaviour

| group | buyers | buy rate |
| --- | ---: | ---: |
| Time-poor IT/corporate couple | 4 | 75%  (thin) |
| Touch-and-feel skeptic | 6 | 67%  (thin) |
| Livspace-burned researcher | 4 | 25%  (thin) |
| Local carpenter loyalist | 4 | 0%  (thin) |
| Deal hunter | 2 | 0%  (thin) |

### By income

| group | buyers | buy rate |
| --- | ---: | ---: |
| under $1,323,000 | 6 | 67%  (thin) |
| $1,323,000 to $1,946,000 | 7 | 43%  (thin) |
| $1,946,000 and up | 7 | 14%  (thin) |

### Why they pass

| reason | buyers | in their words |
| --- | ---: | --- |
| trust | 12 | "After getting burned by Livspace delays, I don't trust any platform that promises local pros and showrooms without clear accountability for post-delivery warranty and service failures." (P002) · "I earn well, but as a touch-and-feel skeptic, I wouldn't trust a platform that has no warehouse when buying furniture or major room finishes without touching the actual swatches first." (P003) |

### Why they buy

| reason | buyers | in their words |
| --- | ---: | --- |
| convenience | 5 | "We are renovating our 3BHK flat and coordinating local furniture, paint, and execution pros while working long hours is an absolute nightmare. If Chaukath actually locks in exact room dimensions and lighting before we spend lakhs, it saves us weeks of running around local showrooms." (P001) · "Since we both work demanding corporate tech hours, having a tool that accurately preserves our actual room lighting and dimensions without needing fancy LiDAR on our mid-range Androids saves us massive weekend running around." (P006) |
| trust | 3 | "I refuse to buy high-ticket furniture or wood finishes without checking real swatches, and Chaukath's physical swatch check and showroom pass directly solve my fear of colors looking completely different under real daylight." (P009) · "I'm about to take possession of a new flat and need to furnish multiple rooms, but I refuse to buy expensive furniture online without checking the wood and fabric swatches in person." (P013) |

### What would flip a no

- A binding, legally enforceable escrow service holding 30% of the payment for 6 months, backed by a direct, penalty-enforced 5-year workmanship guarantee from Chaukath itself.
- Guaranteed full liability and execution responsibility by Chaukath directly, plus doorstep physical swatch delivery before booking.
- If I could actually visit a trusted local physical showroom near me first and verify the exact materials before any money goes through an app.
- Seeing verified local customer references from my exact apartment complex or colony who used it successfully.
- If I could see physical, life-sized mockups in a local showroom near me using my exact room dimensions before paying a single rupee.
- A solid, legally binding warranty backed directly by a physical local store with an established service desk.
- Guaranteed price matching with local showrooms and verified end-to-end execution accountability so I don't get caught between the app and the vendor.
- A physical experience center nearby where I can touch the actual furniture and review vetted local partner showrooms before paying.
- If I could see actual physical proof or a guarantee that the furniture fits my exact dimensions down to the centimeter without guesswork.
- A direct ironclad written warranty and local offline service guarantee from the showroom itself.
- Ironclad execution guarantees with heavy financial penalties for the local partner if deadlines are missed.
- A direct end-to-end execution guarantee backed by a penalty clause for delays and physical material warranty.

Buyers say they would buy **1.0 times** in the first month on average.

20 buyers gave all four price answers. Run founder-pricing's van_westendorp.py on the answers folder.

## Pricing

### 1. Two-Sided Pricing Reality (Corrected by CFO + Van Westendorp)
> Note: `van_westendorp.py` formats output with `$`; all panel responses are **INR (`₹`)** for the optional **Physical Swatch Box / Showroom Verification Pass**.

- **Homeowner Swatch & Showroom Pass (Van Westendorp, 15 valid / 20 responses):**
  - PMC (too cheap): **₹209**
  - OPP (least resistance): **₹209**
  - IPP (indifference point): **₹503**
  - PME (too expensive): **₹2,001**
  - **Acceptable range: `₹209 – ₹2,001`** (median bargain `₹299`, getting expensive `₹999`).
  - **Recommendation:** Charge **₹499 — 100% refundable / credited against any Chaukath-escrowed order** (filters out tire-kickers while removing risk for serious touch-and-feel skeptics!).
- **Seller Take Rate / Commission (CFO-corrected!):**
  - Competitors charge **15–35%** (Pepperfry) and **~30%** (Urban Ladder).
  - Our initial **10% (`₹4,000` on ₹40k GMV)** **LOSES `-₹5,06,400` in Year 1** (`founder/cfo.md`).
  - **Recommended Take Rate: `15%` (`₹6,000`/order) intro → `18–20%` (`₹7,200–₹8,000`) once QC & warranty trust are proven.**
    - At **15% (`₹6,000`)**: Contribution `₹3,760` (63%), break-even **2 orders/day**, Year 1 **+₹9,63,600**, payback **Month 10**.
    - At **20% (`₹8,000`)**: Contribution `₹5,760` (72%), break-even **1 order/day**, Year 1 **+₹24,33,600**, payback **Month 7**.

### 2. Recommended Price Ladder (Good / Better / Best)
| Tier | What's Included | Fee / Margin |
|---|---|---|
| **Good — Plan Free** | Room photo AI preview, exact `#RRGGBB` paint preview, fit-check | **₹0** (lead funnel; cap free AI edits to protect Bedrock cost) |
| **Better — Swatch & Visit Pass** | Doorstep physical fabric/wood/paint swatch box + booked showroom visit at vetted partner | **₹499** (100% credited on purchase) |
| **Best — Chaukath-Protected Order** | Escrow milestone hold (`30%` held until delivery sign-off), pre-dispatch video QC, 1-yr workmanship/snag warranty | **15–18% seller commission** (baked into partner price — zero extra buyer surcharge) |

### 3. Opening Offer (First 50 Orders, Time-Boxed)
- **Founding Apartment Cohort (e.g., 2 gated societies, 60 days):** Free doorstep Swatch Box (₹0 instead of ₹499) + **15% founding partner commission** (instead of 18%) for the first 25 local showrooms who sign the QC & Escrow SLA.

### 4. What to Test with Real Buyers
- Landing page / WhatsApp pilot A/B inside 2 apartment societies: **₹299 vs ₹499** refundable Swatch Box booking fee — measure *deposit-to-order conversion*, not clicks.

### 5. Top Panel Price/Trust Objections
- *"After getting burned by Livspace delays, I don't trust any platform that promises local pros and showrooms without clear accountability for post-delivery warranty and service failures."* (P002)
- *"I earn well, but as a touch-and-feel skeptic, I wouldn't trust a platform that has no warehouse when buying furniture or major room finishes without touching the actual swatches first."* (P003)
- *"Local carpenter / showroom directly avoids paying Chaukath's margin."* (Deal hunter / carpenter loyalist segments — 0% buy rate).

## The offer

### 1. The Buyer's Obstacle List (From Panel + India Reviews)
1. *"I can't buy a ₹40k sofa without touching fabric & sitting on cushions."* (Touch-and-feel)
2. *"Paint looks totally different in my room's daylight vs. phone screen."* (Shade risk)
3. *"What if the seller sends cheap plywood, wrong foam density, or damaged finish?"* (QC risk)
4. *"Who fixes a broken hinge or peeling edge band 3 months later?"* (Post-sales snag risk)
5. *"What if the delivery or painter disappears after taking my deposit?"* (Escrow/delay risk)
6. *"What if the sofa doesn't fit my narrow wall, doorway, or blocks a socket?"* (Dimension risk)
7. *"Why pay through Chaukath instead of paying the shop directly for a cash discount?"* (Leakage)
8. *"I don't own an iPhone with LiDAR."* (Hardware friction)

### 2. The Trimmed, High-Value / Low-Cost Stack
- **Core Offer — "Chaukath Verified Room Upgrade":** Real-photo Before/After preview + exact lighting-preserved paint shade + dimension-checked SKU from a physically audited local showroom — **protected by escrow + pre-dispatch video QC**.
- **Bonus 1 (Kills Touch-and-Feel):** **Doorstep Physical Swatch Box** (real fabric, foam density cube, laminate/wood finish chip, and painted card — ₹350 amortized cost; **zero warehouse needed!**).
- **Bonus 2 (Kills Fit Regret):** **On-Phone Room Fit Guarantee** — if a delivered catalog item fails to match the locked `width_cm × depth_cm` spec or doesn't fit the verified room dimensions, seller replaces/refunds at zero extra cost to buyer.
- **Bonus 3 (Kills Disintermediation):** **Direct-Showroom Price-Match + Escrowed Warranty** — *"Same price as walking into the showroom, PLUS escrow holdback & 1-year snag repair ONLY when you pay through Chaukath."* (Kills the Deal Hunter's reason to sneak offline!)
- **Guarantee (CFO-funded inside ₹600 QC reserve + seller holdback):**
  - **Milestone Escrow:** Buyer pays into escrow → **70% released on pre-dispatch video QC approval**, **30% held for 14 days post-delivery** (zero release until buyer confirms finish, dimensions & snag-free install!).
- **Honest Scarcity:** *"First 50 rooms per launch corridor — capped by our 2 field QC coordinators so every single dispatch gets a real human inspection."*

### 3. Value Equation Score (1–10)
| Factor | v1 (Before) | v2 (With Stack) | What Moved It |
|---|---:|---:|---|
| **Dream Outcome** | 7 | 9 | Guaranteed regret-free finished room |
| **Perceived Likelihood** | **2** | **8** | Swatch Box + Pre-Dispatch Video QC + Escrow 30% Hold |
| **Time to Result** | 6 | 7 | Instant preview + locked dispatch SLAs |
| **Effort & Sacrifice** | 4 | 7 | Zero LiDAR needed, doorstep swatches, single linear flow |

*Next action:* Re-run `founder-consumer --quick` with this v2 pitch after setting up a real Bengaluru society landing page to verify if Livspace-burned buyers (currently 25%) and ₹19.5L+ buyers (14%) flip from No → Yes!

## The numbers

Every number below comes from the input file. Nothing is looked up or guessed.

### One completed room order (₹40k GMV)

| line | per completed room order (₹40k GMV) |
| --- | ---: |
| Price | $4,000.00 |
| cost | -$800.00 |
| cost | -$450.00 |
| cost | -$350.00 |
| cost | -$600.00 |
| cost | -$40.00 |
| **Contribution** (what each completed room order (₹40k GMV) leaves to pay the fixed costs) | **$1,760.00** (44%) |

### The margin that matters

Fixed costs: $150,000 a month (cost $70,000, cost $15,000, cost $20,000, cost $45,000).

- **Break-even: 3 completed room order (₹40k GMV)s a day.** Below that you lose money every month.
- **Profit margin at your plan** (4 a day): **13%** of every sale, after every cost.
- Capacity: 6.0 a day.

### Year 1, month by month

| month | completed room order (₹40k GMV)s a day | revenue | profit | cumulative (after $200,000 startup) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0 | $24,000 | -$139,440 | -$339,440 |
| 2 | 0 | $48,000 | -$128,880 | -$468,320 |
| 3 | 1 | $84,000 | -$113,040 | -$581,360 |
| 4 | 1 | $120,000 | -$97,200 | -$678,560 |
| 5 | 1 | $168,000 | -$76,080 | -$754,640 |
| 6 | 2 | $216,000 | -$54,960 | -$809,600 |
| 7 | 2 | $264,000 | -$33,840 | -$843,440 |
| 8 | 3 | $312,000 | -$12,720 | -$856,160 |
| 9 | 3 | $360,000 | $8,400 | -$847,760 |
| 10 | 3 | $408,000 | $29,520 | -$818,240 |
| 11 | 4 | $456,000 | $50,640 | -$767,600 |
| 12 | 4 | $480,000 | $61,200 | -$706,400 |

- **Year 1 operating profit: -$506,400** on $2,940,000 of revenue.
- After the $200,000 startup spend: -$706,400.
- Startup money earned back: not within year 1.
- Cash you need before it pays for itself: **$856,160**.

### What if

| scenario | margin at plan | break-even a day | year 1 profit |
| --- | ---: | ---: | ---: |
| Base plan | 13% | 3 | -$506,400 |
| Price -10% | 3% | 4 | -$800,400 |
| Volume -20% | 5% | 3 | -$765,120 |
| Unit costs +15% | 4% | 4 | -$753,360 |

### Red flags

- Year 1 loses money on operations (-$506,400).
- The startup spend is not earned back within year 1.

## Marketing

### 1. Positioning (Backed by Panel Buy Rates)
> **Winner segments:** Time-poor IT/corporate couples (**75%** buy), Touch-and-feel skeptics (**67%** buy), Budget renters (**60%** buy).
> **Avoid initially:** Local carpenter loyalists (**0%**), Deal hunters (**0%**).

**Recommended positioning line:**
> *"For busy urban apartment owners taking possession or refreshing a room, Chaukath is the AI-to-showroom platform that lets you touch real swatches at home, verify exact room fit, and protect your money with escrow — unlike risky local carpenters or unresponsive turnkey giants."*

### 2. Starting Channels (3 Only — High Trust, Low CAC)
1. **Apartment Society Handover Partnerships (RWA / MyGate / NoBrokerHood groups):** Zero-waste access to 500–2,000 families getting keys to identical 2BHK/3BHK layouts at once. **Cost:** ₹25,000/mo booth/demo + ₹499 free swatch pass.
2. **Instagram Reels & YouTube Shorts (Real Flat Before/Afters + "Did It Fit?" tests):** Short honest walkthroughs using real apartment rooms (no stock penthouses!). **Cost:** ₹15,000/mo boost in 2–3 pincodes.
3. **Hyperlocal Partner Showroom QR Co-Marketing:** Place Chaukath QR stands inside the 25 onboarded local furniture/paint shops (*"See this sofa in your own room photo first"*). **Cost:** ₹5,000/mo print.

**What we are NOT doing yet:** Pan-India paid Google Ads (too expensive — burns ₹4,000+ CAC), TV/billboards, or targeting budget carpenter-only deals.

### 3. First 10 Hooks (Every One Answers a Real Objection)
1. *"Don't buy a ₹45,000 sofa from a phone screen. Touch the foam & fabric in your flat first."*
2. *"Why AI interior apps lie — and how we keep your real walls, sockets & windows untouched."*
3. *"Burned by Livspace delays? Here's what happens when we hold 30% in escrow until delivery sign-off."*
4. *"Paint looks sage on Instagram and neon in your flat? Preview the exact paint hex under YOUR room's shadows."*
5. *"We counted 2×2 ft tiles on a Redmi phone — zero LiDAR needed — and stopped a ₹60k sofa from blocking the door."*
6. *"Same showroom price. Free physical swatch box. Plus a 1-year snag guarantee you only get on Chaukath."*
7. *"Taking 3BHK possession this month? 12 real families in [Society Name] tested our room fit check before buying."*
8. *"Before a single rupee reaches the seller, we record a timestamped video QC check of your exact unit."*
9. *"Local carpenter quoted 'roughly 10 days'? Lock exact dimensions, finish & delivery date before paying."*
10. *"One room. Zero warehouse markup. Real local showrooms you can actually sit in."*

### 4. Budget & Unit-Economic CAC Cap
- **Fixed launch baseline:** `₹45,000/mo` (matches `numbers.json`).
- **Max allowable CAC:** At 15% take rate (`₹3,760` contribution/order) and `1.0` order/month → keep blended CAC **≤ ₹1,200** (payback in 1 order, room for profit!). At 10% (`₹1,760` contribution), paid ads cannot work.
- **3 Weekly Numbers to Watch:**
  1. Swatch Box / Showroom bookings per society (**target ≥ 15/wk**).
  2. **Booking → Escrowed Order conversion** (**target ≥ 30%**; if `<15%`, fix QC/trust messaging).
  3. **Offline leakage rate** (**red flag if > 15%**).

## Brand

### 1. Name Audit: **Chaukath** ("Threshold / Doorway")
- **Strength:** Deeply Indian, warm, memorable, immediately evokes crossing into a finished home — stands apart from generic English compounds (`Livspace`, `HomeLane`, `ReimagineHome`).
- **Checks to finish before spending on scaling:**
  - **Trademark (IP India — `tmrsearch.ipindia.gov.in`):** Check **Class 35** (online marketplace/retail intermediation), **Class 42** (AI/interior design software), and **Class 37** (installation/painting/carpentry services). *Not legal advice — confirm with a trademark attorney.*
  - **Domains:** Verify `chaukath.in`, `chaukath.com`, `getchaukath.com`.
  - **Handles:** `@chaukath.in` / `@chaukathhome` on Instagram, YouTube, X.
  - **Competitor confusion:** Zero overlap with Livspace, HomeLane, Pepperfry, Urban Ladder, Beautiful Homes.

### 2. Promise, Taglines & Voice
- **One-line Promise:** *"See it in your real room, touch the real material, pay only when it checks out."*
- **Taglines:**
  1. *From Inspiration to Reality.* (existing — clear & warm)
  2. *Touch before you trust. Protected before you pay.*
  3. *Your real room. Real local makers. Zero guesswork.*
- **Voice (3 Adjectives):**
  - **Grounded** — DO quote exact cm/sqft/INR & honest *"estimated"* labels; DON'T use hype like *"magical AI dream home"*.
  - **Warm** — DO sound like a trustworthy architect friend; DON'T sound like a corporate call center.
  - **Protective** — DO lead with swatches, QC videos & escrow; DON'T hide return limits in fine print.

### 3. Visual Identity (Existing Design System — WCAG Checked)
- **Warm Ivory `#FAF7F2`** (primary canvas — calm, editorial, welcoming)
- **Deep Forest Green `#2E4D36`** (primary CTA & trust accents — high contrast with `#FFFFFF`, ratio **> 9:1** WCAG AAA)
- **Terracotta `#85532F`** (warm secondary accent, budget ranges, width lines)
- **Soft Sage `#6D8063`** (confirmed walls, verified badges, muted tints `#EDF2EC`)
- **Charcoal `#252525`** / **Muted Stone `#77736D`** (body & secondary text)
- **Typography:** `Inter` (clean, legible on mid-range Android screens; free Google Font / SIL OFL).
- **Logo Brief:** Minimalist doorway/arch (`Chaukath`) that reads crisply at `48×48` launcher icon scale (`#2E4D36` bg, `#FAF7F2` mark — already generated & live in Android mipmaps).

### 4. First 5 Touchpoints
1. **Home Screen:** Clean room-photo upload + 1-line outcome promise (no dense multi-step manual!).
2. **Physical Swatch Box:** Kraft cardboard box with printed QR back to the user's exact room chat + real fabric/foam/paint chip cards.
3. **Pre-Dispatch QC Video Message:** WhatsApp/app video clip showing real wood grain, cushion press test, tape-measure proof of `width × depth`, and serial sticker.
4. **Receipt / Escrow Confirmation:** Plain-English 70/30 release schedule + direct snag-claim WhatsApp number.
5. **First Complaint Reply:** Acknowledge in **< 2 hours**, freeze the remaining 30% escrow immediately, dispatch replacement/repair within 48 hrs.

## Operations

> Directly answers the founder's #1 concern: **"How do we onboard fragmented retail sellers AND control quality without owning warehouses?"**

### 1. The Zero-Warehouse QC Playbook (How Urban Ladder / Livspace Quality Works Asset-Light)
**NEVER rely on open self-serve CSV uploads at launch.** Do this for the first **25–30 stores** in **1 metro cluster** (e.g., East/South Bengaluru):

#### A. 4-Gate Seller Onboarding Checklist (Field Coordinator Visits Store)
1. **Identity & Legal:** GST certificate, physical showroom address check, active Google Maps reviews (`≥ 4.2★`, ≥ 25 reviews), signed **Chaukath Price-Parity & Escrow SLA**.
2. **Physical Audit of Hero SKUs (10–20 SKUs/store max at launch!):** Coordinator **personally** tapes `width × depth × height cm`, photographs natural-light finish, logs **foam density (e.g. 40D HR vs 28D)**, **wood type (solid Sheesham vs MDF/rubberwood)**, and collects physical **fabric/laminate swatch cuttings** for the Swatch Box!
3. **Price-Parity & Holdback Rule:** Same or lower price as walk-in showroom; **seller agrees to 30% 14-day escrow holdback** + **mandatory replacement on spec mismatch**.
4. **Only THEN** flip `is_verified = True` via `X-Admin-Key` API (`pending_review` stays visible until audited!).

#### B. 3-Checkpoint Order QC (Before Money Moves!)
1. **Order Lock:** Buyer places order into **escrow** (UPI/Razorpay Route / Nodal escrow — confirm RBI guidelines with CA/lawyer).
2. **Pre-Dispatch Video Proof (Gate to release 70%):** Seller records a **30-second uncut video** showing: tape measure on width/depth, fabric/finish close-up, corner joints, packaging foam corners, and buyer order code written on paper. Coordinator approves in < 2 hrs!
3. **Delivery Snag Check (Gate to release final 30% after 14 days):** Buyer inspects on delivery, uploads 2 photos inside app Milestones/Snags, checks wobbling/scratches/color. **Any mismatch freezes the 30% automatically** until fixed!

#### C. Solving the "Touch, Feel & Inspect" Problem
1. **Home Swatch Box (₹499 refundable):** Couriered within 24 hrs containing **3–5 curated fabric/wood/laminate/paint chips** matched to the buyer's exact room chat.
2. **Escrowed Showroom Visit:** Buyer books a timed visit to the vetted partner store via Chaukath app → **store QR check-in** tracks the attribution → **direct-order warranty & 1-yr snag fix apply ONLY to Chaukath-escrowed receipts**.

### 2. Lean Day-One Team (1 City Cluster)
- **Founder:** Product, partner negotiation, society tie-ups, escalations.
- **2 × Field Onboarding / QC Coordinators (₹35,000/mo each):** Showroom audits, SKU measuring/photos, swatch-box packing, pre-dispatch video QC reviews, snag visits.
- **Logistics Partner:** Local on-demand (Porter / Shadowfax / partner's own tempo — **no warehouse lease**).

### 3. Core Tech Stack & External Services Needed
- **Payments/Escrow:** Razorpay Route / Cashfree Split Payments (~2% GMV; confirm nodal/escrow compliance with CA).
- **SMS/WhatsApp OTP:** MSG91 or Fast2SMS (replace `OTP_MODE=dev`; zero AWS SNS needed).
- **AI:** AWS Bedrock only (strict rule honored).
- **Accounting:** Zoho Books / Tally + GSTTCS/TDS compliance (Indian e-commerce operators have **Section 194-O TDS / GST TCS** obligations — **confirm with CA before going live**).

### 4. Top Risk Register
| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| **Offline UPI leakage after showroom visit** | **Very High** | **Critical** | Direct-price parity + Chaukath-only 30% escrow hold & 1-yr snag warranty + QR-tracked showroom rewards |
| **Seller ships lower foam / scratched wood** | High | Critical | Uncut 30s tape-measure QC video BEFORE 70% release + 30% holdback clawback |
| **Transit damage on sofas/mirrors** | High | High | Mandatory corner-guard video check + 48-hr replacement SLA + transit insurance option |
| **Buyer dislikes color in real daylight** | Medium | High | Exact `#RRGGBB` paint tint + physical swatch card warning before ordering |
| **Low-tech seller refuses app/CSV** | Very High | Medium | Coordinator photographs & enters SKUs for them via ops tablet/sheet |
| **AWS Bedrock bill spike from free browsers** | Medium | Medium | Rate-limit free AI renders (e.g. 3 free renders/phone/day + invite code) |

## Launch plan

### 1. Cheapest Real-World Test FIRST (Before Coding More Features!)
**Do NOT spend ₹2L startup or scale ads until this passes:**
- **Test:** Run a **30-day "Concierge Room Makeover" pilot** inside **2 newly handed-over gated societies** (e.g., Whitefield/Sarjapur Bengaluru or Noida Extension).
- **How:** Offer **only 2 core categories** (Exact-Shade Wall Painting + Living Room Sofas/Rugs) via Chaukath app + WhatsApp Swatch Box concierge.
- **Pre-committed Success Line (vs. 40% simulated panel):**
  - **20+ homeowners** pay the **₹499 refundable Swatch Box / Showroom Visit deposit**.
  - **≥ 8 completed escrowed orders** (≥ ₹3.2L GMV) with **< 15% offline leakage** and **0 unresolved defect disputes**.
  - If `< 8` real deposits in 30 days → pause expansion and fix offer/trust/pricing before spending money!

### 2. 6-Week Countdown
| Week | Focus | Owner | Critical Path? |
|---|---|---|---|
| **Wk 1** | Register entity/GST, apply for Razorpay Route/Cashfree, connect MSG91 SMS OTP (`OTP_MODE=sms`), set `ADMIN_API_KEY` + rotate ngrok token / deploy API to VPS | Founder | **YES** |
| **Wk 2** | Field-audit **first 15 showrooms** (10 Furniture/Rugs, 5 Paint/Pro teams); capture real photos, dimensions, foam density, hex swatches & sign Price-Parity/Escrow SLA | Founder + 2 Field Coord | **YES** |
| **Wk 3** | Assemble **50 Physical Swatch Boxes**; simplify app nav to hero wedge (`Home` + `Room/Paint` + `Explore` + `Projects`); move B2B onboarding to ops link | Founder | Yes |
| **Wk 4** | Soft launch with 10 friends/neighbors (end-to-end ₹499 deposit → swatch box → pre-dispatch video QC → 70/30 escrow payout) | All | **YES** |
| **Wk 5** | Society RWA weekend kiosk / WhatsApp group launch in **Society #1** | Field Coord | Yes |
| **Wk 6** | Expand to **Society #2**, publish 3 real verified customer Before/Afters (with permission!) | Founder | No |

### 3. First 30 Days Review Gates
- **Day 7:** Are sellers responding to video-QC requests in `< 4 hrs`? Are swatch boxes arriving in `< 24 hrs`?
- **Day 14:** Track **offline leakage** (call every showroom-visit buyer who didn't checkout!).
- **Day 30:** Review **actual deposit-to-order %**, **actual defect/snag %**, and **effective take rate** (target **≥ 15%**). Only unlock Tier-2/additional categories after hitting **2+ orders/day break-even**.

_The panel is simulated buyers and the numbers are projections from your inputs. Confirm demand with real customers and costs with real quotes before you spend. Not financial, legal or tax advice._
