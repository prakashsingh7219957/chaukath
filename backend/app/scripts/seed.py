"""Idempotent database seed for plugins, model profiles, sellers, products & pros."""

from sqlalchemy import select

from app.core.config import settings
from app.core.database import SessionLocal
from app.models import ModelProfile, Plugin, Product, Professional, Seller


def seed() -> None:
    db = SessionLocal()
    try:
        # Plugins
        plugins_data = [
            ("room_designer", "Room Designer", "Generate & refine interior concepts from prompts or room photos.", "auto_awesome", True),
            ("product_search", "Product Search", "Match furniture, lighting & décor from verified sellers.", "chair", True),
            ("material_finder", "Material Finder", "Suggest laminates, flooring, veneers & paint finishes.", "layers", False),
            ("cost_estimator", "Cost Estimator", "Break down indicative room renovation budgets in INR.", "calculate", True),
            ("professional_finder", "Professional Finder", "Discover designers, carpenters, electricians & contractors.", "engineering", False),
            ("project_planner", "Project Planner", "Turn a concept into milestones, orders & site visits.", "checklist", False),
        ]
        for key, name, desc, icon, enabled in plugins_data:
            if not db.scalar(select(Plugin).where(Plugin.key == key)):
                db.add(Plugin(key=key, name=name, description=desc, icon_name=icon, is_enabled_default=enabled))

        # Logical model profiles (underlying IDs stay strictly on backend)
        models_data = [
            ("standard", "Standard", "Fast everyday planning, product search & cost estimates.", settings.ai_provider, settings.standard_model_id or "unset", True),
            ("advanced", "Advanced", "Deeper layout reasoning, multi-room budgeting & BOM planning.", settings.ai_provider, settings.advanced_model_id or "unset", False),
            ("creative", "Creative", "Richer visual concepts, bold palettes & curated styling.", settings.ai_provider, settings.creative_model_id or "unset", False),
        ]
        for key, name, desc, provider, model_id, is_default in models_data:
            existing = db.scalar(select(ModelProfile).where(ModelProfile.key == key))
            if not existing:
                db.add(ModelProfile(key=key, name=name, description=desc, provider=provider, provider_model_id=model_id, is_default=is_default, is_active=True))

        # Sellers
        sellers_map: dict[str, Seller] = {}
        sellers_data = [
            ("Kora Living Studio", "Bengaluru", "hello@koraliving.in", 4.8, True),
            ("Timber & Loom", "Mumbai", "care@timberloom.in", 4.7, True),
            ("Aangan Brassworks", "Jaipur", "orders@aanganbrass.in", 4.6, True),
            ("Bunyaad Weaves", "New Delhi", "studio@bunyaadweaves.in", 4.9, True),
        ]
        for bname, city, email, rating, verified in sellers_data:
            seller = db.scalar(select(Seller).where(Seller.business_name == bname))
            if not seller:
                seller = Seller(business_name=bname, city=city, contact_email=email, rating=rating, is_verified=verified)
                db.add(seller)
                db.flush()
            sellers_map[bname] = seller

        # Products
        products_data = [
            ("Kora Living Studio", "Sofa – Modern Beige Linen", "Furniture", 42999, "In Stock (Made to Order)", "3–5 days", "Generously proportioned 3-seater sofa upholstered in breathable oatmeal linen over a kiln-dried solid teak inner frame.", "214 × 90 × 82 cm", "Performance Linen & Solid Oak Legs", {"Seating": "3 Adults", "Warranty": "5 years"}, False),
            ("Timber & Loom", "Fluted Walnut Coffee Table", "Furniture", 14999, "In Stock", "3–4 days", "Round sculptural coffee table crafted with vertical fluted walnut veneer and matte protective finish.", "85 × 85 × 38 cm", "Walnut Veneer & Solid Ash Core", {"Shape": "Circular", "Assembly": "Pre-assembled"}, False),
            ("Aangan Brassworks", "Brushed Brass Dome Pendant", "Lighting", 6499, "In Stock", "2–3 days", "Hand-spun brushed brass dome pendant light casting a warm, glare-free ambient pool.", "38 × 38 × 24 cm", "Hand-spun Brass Alloy", {"Color Temp": "2700K Warm", "Warranty": "2 years"}, False),
            ("Bunyaad Weaves", "Ivory Handwoven Wool Rug", "Décor", 8999, "In Stock", "3–4 days", "Flat-woven artisan wool rug featuring subtle geometric motifs in warm ivory and muted taupe.", "180 × 240 cm", "85% Wool, 15% Cotton", {"Weave": "Handloom flat weave", "Origin": "Bhadohi"}, False),
            ("Timber & Loom", "Oak & Bouclé Accent Chair", "Furniture", 18499, "Limited Stock", "5–7 days", "Warm sculptural lounge chair pairing curved solid white oak arms with tactile cream bouclé upholstery.", "70 × 76 × 78 cm", "Solid White Oak & Cream Bouclé", {"Max Load": "130 kg", "Warranty": "3 years"}, True),
        ]
        for sname, name, cat, price, avail, eta, desc, dims, mat, specs, req_q in products_data:
            if not db.scalar(select(Product).where(Product.name == name)):
                db.add(Product(seller_id=sellers_map[sname].id, name=name, category=cat, price=price, availability=avail, delivery_estimate=eta, description=desc, dimensions=dims, material=mat, specs_json=specs, requires_quote=req_q))

        # Professionals
        pros_data = [
            ("Riya Sharma", "Interior Designers", "Warm Minimal & Contemporary Homes", 9, "Indiranagar, Bengaluru", 2000, "visit", 4.8, 320, True, "Specializes in light-filled Indian apartments using natural wood and practical modular storage."),
            ("Arjun Mehta", "Contractors", "Turnkey Renovation & Civil Work", 12, "HSR Layout, Bengaluru", 1800, "visit", 4.7, 250, True, "End-to-end residential execution covering false ceilings, electrical, flooring, and carpentry."),
            ("Neha Kapoor", "Interior Designers", "Modular Kitchens & Wardrobes", 7, "Koramangala, Bengaluru", 1900, "visit", 4.6, 180, True, "Designs ergonomic kitchens and living wall systems tailored to Indian cooking habits."),
            ("Vikram Reddy", "Carpenters", "Fluted Paneling & Bespoke Furniture", 14, "Whitefield, Bengaluru", 1500, "visit", 4.8, 210, True, "Master woodworker crafting fluted TV walls, solid oak consoles, and veneer cabinetry."),
            ("Suresh Nair", "Electricians", "Cove LED & Smart Lighting", 11, "Jayanagar, Bengaluru", 800, "visit", 4.7, 145, True, "Certified residential electrician specializing in layered warm lighting circuits and dimmers."),
        ]
        for name, cat, spec, yrs, loc, charge, unit, rating, reviews, verified, bio in pros_data:
            if not db.scalar(select(Professional).where(Professional.full_name == name)):
                db.add(Professional(full_name=name, category=cat, specialization=spec, experience_years=yrs, service_location=loc, consultation_charge=charge, charge_unit=unit, rating=rating, review_count=reviews, is_verified=verified, bio=bio))

        db.commit()
        print("SEED_COMPLETE")
    finally:
        db.close()


if __name__ == "__main__":
    seed()
