"""Normalized PostgreSQL SQLAlchemy 2.0 models for Chaukath.

Covers all 19 requested tables with UUID primary keys and timestamps.
Image binaries live outside PostgreSQL via object-storage keys.
"""

import uuid

from sqlalchemy import (
    Boolean,
    Float,
    ForeignKey,
    Integer,
    JSON,
    Numeric,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.database import Base, UUIDTimestampMixin


class User(UUIDTimestampMixin, Base):
    __tablename__ = "users"

    full_name: Mapped[str] = mapped_column(String(140), nullable=False)
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True, nullable=False)
    phone: Mapped[str | None] = mapped_column(String(32), nullable=True)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    avatar_storage_key: Mapped[str | None] = mapped_column(String(512), nullable=True)
    city: Mapped[str | None] = mapped_column(String(120), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    free_credits_balance: Mapped[int] = mapped_column(
        Integer, default=500, server_default="500", nullable=False
    )
    paid_credits_balance: Mapped[int] = mapped_column(
        Integer, default=0, server_default="0", nullable=False
    )
    subscription_tier: Mapped[str] = mapped_column(
        String(40), default="free", server_default="free", nullable=False
    )
    subscription_status: Mapped[str] = mapped_column(
        String(40), default="active", server_default="active", nullable=False
    )

    addresses: Mapped[list["UserAddress"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    projects: Mapped[list["Project"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    conversations: Mapped[list["Conversation"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )


class UserAddress(UUIDTimestampMixin, Base):
    __tablename__ = "user_addresses"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    label: Mapped[str] = mapped_column(String(60), default="Home")
    line1: Mapped[str] = mapped_column(String(255), nullable=False)
    line2: Mapped[str | None] = mapped_column(String(255), nullable=True)
    city: Mapped[str] = mapped_column(String(100), nullable=False)
    state: Mapped[str] = mapped_column(String(100), nullable=False)
    postal_code: Mapped[str] = mapped_column(String(20), nullable=False)
    is_default: Mapped[bool] = mapped_column(Boolean, default=False)

    user: Mapped["User"] = relationship(back_populates="addresses")


class Project(UUIDTimestampMixin, Base):
    __tablename__ = "projects"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(180), nullable=False)
    property_type: Mapped[str] = mapped_column(String(80), default="Apartment")
    location: Mapped[str | None] = mapped_column(String(180), nullable=True)
    status: Mapped[str] = mapped_column(String(40), default="planning", index=True)
    budget_target: Mapped[float] = mapped_column(Numeric(12, 2), default=0)
    selected_design_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )

    user: Mapped["User"] = relationship(back_populates="projects")
    rooms: Mapped[list["Room"]] = relationship(
        back_populates="project", cascade="all, delete-orphan"
    )
    conversations: Mapped[list["Conversation"]] = relationship(back_populates="project")
    milestones: Mapped[list["ProjectMilestone"]] = relationship(
        back_populates="project", cascade="all, delete-orphan"
    )


class Room(UUIDTimestampMixin, Base):
    __tablename__ = "rooms"

    project_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("projects.id", ondelete="CASCADE"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    room_type: Mapped[str] = mapped_column(String(60), nullable=False)
    area_sqft: Mapped[float | None] = mapped_column(Float, nullable=True)
    dimensions_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)

    project: Mapped["Project"] = relationship(back_populates="rooms")


class Conversation(UUIDTimestampMixin, Base):
    """Supports project association while allowing initial chats before project creation."""

    __tablename__ = "conversations"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    project_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("projects.id", ondelete="SET NULL"), nullable=True, index=True
    )
    title: Mapped[str] = mapped_column(String(180), default="New Home Design Chat")
    active_room_type: Mapped[str | None] = mapped_column(String(60), nullable=True)
    active_model_key: Mapped[str] = mapped_column(String(40), default="standard")
    enabled_plugins_json: Mapped[list[str]] = mapped_column(JSON, default=list)
    room_context_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)

    user: Mapped["User"] = relationship(back_populates="conversations")
    project: Mapped["Project | None"] = relationship(back_populates="conversations")
    messages: Mapped[list["Message"]] = relationship(
        back_populates="conversation", cascade="all, delete-orphan"
    )


class Message(UUIDTimestampMixin, Base):
    __tablename__ = "messages"

    conversation_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("conversations.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    role: Mapped[str] = mapped_column(String(20), nullable=False)  # user | assistant | system
    content: Mapped[str] = mapped_column(Text, nullable=False)
    content_type: Mapped[str] = mapped_column(String(40), default="text")
    metadata_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)

    conversation: Mapped["Conversation"] = relationship(back_populates="messages")
    attachments: Mapped[list["MessageAttachment"]] = relationship(
        back_populates="message", cascade="all, delete-orphan"
    )


class MessageAttachment(UUIDTimestampMixin, Base):
    __tablename__ = "message_attachments"

    message_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("messages.id", ondelete="CASCADE"), nullable=False, index=True
    )
    storage_key: Mapped[str] = mapped_column(String(512), nullable=False)
    original_filename: Mapped[str] = mapped_column(String(255), nullable=False)
    mime_type: Mapped[str] = mapped_column(String(100), default="image/jpeg")
    size_bytes: Mapped[int] = mapped_column(Integer, default=0)

    message: Mapped["Message"] = relationship(back_populates="attachments")


class Design(UUIDTimestampMixin, Base):
    __tablename__ = "designs"

    user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True
    )
    conversation_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("conversations.id", ondelete="SET NULL"), nullable=True, index=True
    )
    project_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("projects.id", ondelete="SET NULL"), nullable=True, index=True
    )
    room_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("rooms.id", ondelete="SET NULL"), nullable=True
    )
    room_type: Mapped[str | None] = mapped_column(String(80), nullable=True)
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    style_tag: Mapped[str] = mapped_column(String(80), nullable=False)
    short_description: Mapped[str] = mapped_column(Text, nullable=False)
    image_storage_key: Mapped[str] = mapped_column(String(512), nullable=False)
    source_storage_key: Mapped[str | None] = mapped_column(String(512), nullable=True)
    room_context_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    budget_min: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    budget_max: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    is_saved: Mapped[bool] = mapped_column(Boolean, default=False)
    is_ai_mock: Mapped[bool] = mapped_column(Boolean, default=True)

    versions: Mapped[list["DesignVersion"]] = relationship(
        back_populates="design", cascade="all, delete-orphan"
    )


class DesignVersion(UUIDTimestampMixin, Base):
    __tablename__ = "design_versions"

    design_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("designs.id", ondelete="CASCADE"), nullable=False, index=True
    )
    version_number: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    modification_prompt: Mapped[str | None] = mapped_column(Text, nullable=True)
    image_storage_key: Mapped[str] = mapped_column(String(512), nullable=False)
    spec_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)

    design: Mapped["Design"] = relationship(back_populates="versions")


class Seller(UUIDTimestampMixin, Base):
    __tablename__ = "sellers"

    owner_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    business_name: Mapped[str] = mapped_column(String(180), nullable=False)
    provider_type: Mapped[str] = mapped_column(String(80), default="Furniture", index=True)
    city: Mapped[str] = mapped_column(String(100), nullable=False)
    contact_email: Mapped[str] = mapped_column(String(255), nullable=False)
    phone: Mapped[str | None] = mapped_column(String(32), nullable=True)
    address: Mapped[str | None] = mapped_column(String(255), nullable=True)
    gst_number: Mapped[str | None] = mapped_column(String(32), nullable=True)
    service_areas_json: Mapped[list[str] | None] = mapped_column(JSON, nullable=True)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    onboarding_status: Mapped[str] = mapped_column(String(40), default="pending_review", index=True)
    rating: Mapped[float] = mapped_column(Float, default=0.0)
    is_verified: Mapped[bool] = mapped_column(Boolean, default=False)

    products: Mapped[list["Product"]] = relationship(
        back_populates="seller", cascade="all, delete-orphan"
    )


class Product(UUIDTimestampMixin, Base):
    __tablename__ = "products"

    seller_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sellers.id", ondelete="CASCADE"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    category: Mapped[str] = mapped_column(String(80), index=True, nullable=False)
    brand: Mapped[str | None] = mapped_column(String(120), nullable=True)
    sku: Mapped[str | None] = mapped_column(String(80), nullable=True)
    price: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    currency: Mapped[str] = mapped_column(String(8), default="INR")
    unit_label: Mapped[str] = mapped_column(String(40), default="piece")
    availability: Mapped[str] = mapped_column(String(60), default="In Stock")
    delivery_estimate: Mapped[str | None] = mapped_column(String(80), nullable=True)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    dimensions: Mapped[str | None] = mapped_column(String(120), nullable=True)
    width_cm: Mapped[float | None] = mapped_column(Float, nullable=True)
    depth_cm: Mapped[float | None] = mapped_column(Float, nullable=True)
    height_cm: Mapped[float | None] = mapped_column(Float, nullable=True)
    coverage_sqft: Mapped[float | None] = mapped_column(Float, nullable=True)
    color_finish: Mapped[str | None] = mapped_column(String(120), nullable=True)
    hex_code: Mapped[str | None] = mapped_column(String(16), nullable=True)
    stock_qty: Mapped[int | None] = mapped_column(Integer, nullable=True)
    warranty_months: Mapped[int | None] = mapped_column(Integer, nullable=True)
    moq: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    material: Mapped[str | None] = mapped_column(String(160), nullable=True)
    specs_json: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    image_storage_key: Mapped[str | None] = mapped_column(String(512), nullable=True)
    requires_quote: Mapped[bool] = mapped_column(Boolean, default=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    seller: Mapped["Seller"] = relationship(back_populates="products")


class Professional(UUIDTimestampMixin, Base):
    __tablename__ = "professionals"

    owner_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    full_name: Mapped[str] = mapped_column(String(160), nullable=False)
    category: Mapped[str] = mapped_column(String(80), index=True, nullable=False)
    specialization: Mapped[str] = mapped_column(String(180), nullable=False)
    phone: Mapped[str | None] = mapped_column(String(32), nullable=True)
    experience_years: Mapped[int] = mapped_column(Integer, default=1)
    service_location: Mapped[str] = mapped_column(String(160), nullable=False)
    consultation_charge: Mapped[float] = mapped_column(Numeric(10, 2), default=0)
    charge_unit: Mapped[str] = mapped_column(String(40), default="visit")
    rating: Mapped[float] = mapped_column(Float, default=0.0)
    review_count: Mapped[int] = mapped_column(Integer, default=0)
    onboarding_status: Mapped[str] = mapped_column(String(40), default="pending_review", index=True)
    is_verified: Mapped[bool] = mapped_column(Boolean, default=False)
    bio: Mapped[str | None] = mapped_column(Text, nullable=True)
    avatar_storage_key: Mapped[str | None] = mapped_column(String(512), nullable=True)


class Quotation(UUIDTimestampMixin, Base):
    __tablename__ = "quotations"

    project_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("projects.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    professional_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("professionals.id", ondelete="SET NULL"), nullable=True
    )
    seller_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sellers.id", ondelete="SET NULL"), nullable=True
    )
    scope: Mapped[str] = mapped_column(Text, nullable=False)
    estimated_amount: Mapped[float] = mapped_column(Numeric(12, 2), default=0)
    status: Mapped[str] = mapped_column(String(40), default="requested")


class Order(UUIDTimestampMixin, Base):
    __tablename__ = "orders"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    project_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("projects.id", ondelete="SET NULL"), nullable=True
    )
    status: Mapped[str] = mapped_column(String(40), default="pending")
    escrow_status: Mapped[str] = mapped_column(
        String(40), default="pending_payment", index=True
    )  # pending_payment | held_70_30 | qc_approved_70_released | snag_frozen | completed_released
    qc_media_key: Mapped[str | None] = mapped_column(String(512), nullable=True)
    qc_notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    snag_note: Mapped[str | None] = mapped_column(Text, nullable=True)
    snag_photo_key: Mapped[str | None] = mapped_column(String(512), nullable=True)
    warranty_months: Mapped[int] = mapped_column(Integer, default=12, nullable=False)
    total_amount: Mapped[float] = mapped_column(Numeric(12, 2), default=0)
    currency: Mapped[str] = mapped_column(String(8), default="INR")

    items: Mapped[list["OrderItem"]] = relationship(
        back_populates="order", cascade="all, delete-orphan"
    )


class SwatchBooking(UUIDTimestampMixin, Base):
    """Doorstep Physical Swatch Box or QR-tracked Partner Showroom Visit (₹499 refundable)."""

    __tablename__ = "swatch_bookings"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    seller_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sellers.id", ondelete="SET NULL"), nullable=True
    )
    booking_type: Mapped[str] = mapped_column(
        String(32), default="swatch_box", nullable=False
    )  # swatch_box | showroom_visit
    fee_amount: Mapped[float] = mapped_column(Numeric(10, 2), default=499, nullable=False)
    refundable_credit: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    delivery_address: Mapped[str | None] = mapped_column(String(300), nullable=True)
    scheduled_date: Mapped[str | None] = mapped_column(String(40), nullable=True)
    qr_checkin_code: Mapped[str] = mapped_column(String(24), unique=True, index=True, nullable=False)
    status: Mapped[str] = mapped_column(
        String(32), default="requested", nullable=False
    )  # requested | dispatched | checked_in | credited | cancelled
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)


class OrderItem(UUIDTimestampMixin, Base):
    __tablename__ = "order_items"

    order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("orders.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="RESTRICT"), nullable=False
    )
    seller_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sellers.id", ondelete="RESTRICT"), nullable=False
    )
    quantity: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    unit_price: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)

    order: Mapped["Order"] = relationship(back_populates="items")


class Plugin(UUIDTimestampMixin, Base):
    __tablename__ = "plugins"

    key: Mapped[str] = mapped_column(String(60), unique=True, nullable=False)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    icon_name: Mapped[str] = mapped_column(String(60), default="auto_awesome")
    is_enabled_default: Mapped[bool] = mapped_column(Boolean, default=False)


class ModelProfile(UUIDTimestampMixin, Base):
    """Logical model profile; provider & underlying model ID stay on backend."""

    __tablename__ = "model_profiles"

    key: Mapped[str] = mapped_column(String(40), unique=True, nullable=False)
    name: Mapped[str] = mapped_column(String(80), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    provider: Mapped[str] = mapped_column(String(60), default="mock")
    provider_model_id: Mapped[str] = mapped_column(String(120), nullable=False)
    is_default: Mapped[bool] = mapped_column(Boolean, default=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)


class ProjectMilestone(UUIDTimestampMixin, Base):
    __tablename__ = "project_milestones"

    project_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("projects.id", ondelete="CASCADE"), nullable=False, index=True
    )
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    subtitle: Mapped[str | None] = mapped_column(String(255), nullable=True)
    sort_order: Mapped[int] = mapped_column(Integer, default=0)
    is_completed: Mapped[bool] = mapped_column(Boolean, default=False)

    project: Mapped["Project"] = relationship(back_populates="milestones")


class OtpCode(UUIDTimestampMixin, Base):
    """Hashed 6-digit phone OTP challenges (no AWS SNS/Cognito used)."""

    __tablename__ = "otp_codes"

    phone: Mapped[str] = mapped_column(String(32), index=True, nullable=False)
    code_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    attempts: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    is_used: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    expires_at: Mapped[str] = mapped_column(String(40), nullable=False)


class WishlistItem(UUIDTimestampMixin, Base):
    __tablename__ = "wishlist"
    __table_args__ = (
        UniqueConstraint("user_id", "product_id", name="uq_wishlist_user_product"),
    )

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="CASCADE"), nullable=False
    )


class Subscription(UUIDTimestampMixin, Base):
    """User credit subscription / pack purchases (₹100 per 100 credits)."""

    __tablename__ = "subscriptions"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    model_tier_key: Mapped[str] = mapped_column(
        String(40), default="standard", server_default="standard", nullable=False, index=True
    )
    plan_key: Mapped[str] = mapped_column(String(60), nullable=False)
    plan_name: Mapped[str] = mapped_column(String(120), nullable=False)
    amount_inr: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    credits_granted: Mapped[int] = mapped_column(Integer, nullable=False)
    estimated_bedrock_budget_inr: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    expected_margin_inr: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    status: Mapped[str] = mapped_column(
        String(40), default="pilot_active", nullable=False
    )  # pilot_active | pending_payment | active | cancelled
    payment_mode: Mapped[str] = mapped_column(String(24), default="pilot", nullable=False)
    external_payment_id: Mapped[str | None] = mapped_column(String(120), nullable=True)


class CreditTransaction(UUIDTimestampMixin, Base):
    """Immutable audit ledger tracing every credit grant, chat turn, and render."""

    __tablename__ = "credit_transactions"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    tx_type: Mapped[str] = mapped_column(
        String(40), nullable=False, index=True
    )  # signup_bonus | subscription_grant | ai_chat | image_render | image_edit | refund
    model_profile_key: Mapped[str | None] = mapped_column(String(40), nullable=True)
    credits_delta: Mapped[int] = mapped_column(Integer, nullable=False)
    free_delta: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    paid_delta: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    bedrock_cost_inr: Mapped[float] = mapped_column(Numeric(12, 4), default=0, nullable=False)
    charged_inr: Mapped[float] = mapped_column(Numeric(12, 4), default=0, nullable=False)
    markup_multiplier: Mapped[float] = mapped_column(Numeric(6, 3), default=1.20, nullable=False)
    input_tokens: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    output_tokens: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    plan_key: Mapped[str | None] = mapped_column(String(60), nullable=True)
    payment_mode: Mapped[str | None] = mapped_column(String(24), nullable=True)
    note: Mapped[str | None] = mapped_column(String(255), nullable=True)
    reference_id: Mapped[str | None] = mapped_column(String(120), nullable=True)


class ModelCreditWallet(UUIDTimestampMixin, Base):
    """Separate per-model credit balance (Core / Pro / Max) per user."""

    __tablename__ = "model_credit_wallets"
    __table_args__ = (
        UniqueConstraint("user_id", "model_tier_key", name="uq_wallet_user_model_tier"),
    )

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    model_tier_key: Mapped[str] = mapped_column(
        String(40), nullable=False, index=True
    )  # standard (Core) | pro (Pro) | apex (Max)
    free_credits: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    paid_credits: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
