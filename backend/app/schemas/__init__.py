"""Pydantic v2 request/response schemas for Chaukath API v1."""

from datetime import datetime
from typing import Any
import uuid

from pydantic import BaseModel, ConfigDict, EmailStr, Field


class ORMBase(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# --- Phone + OTP Auth ---
class OtpSendRequest(BaseModel):
    phone: str = Field(min_length=10, max_length=20)


class OtpSendResponse(BaseModel):
    phone: str
    expires_in_seconds: int
    delivery_mode: str
    dev_otp: str | None = None
    message: str


class OtpVerifyRequest(BaseModel):
    phone: str = Field(min_length=10, max_length=20)
    otp: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")


# --- Auth ---
class RegisterRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=140)
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    phone: str | None = Field(default=None, max_length=32)
    city: str | None = Field(default=None, max_length=120)
    invite_code: str | None = Field(default=None, max_length=64)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshRequest(BaseModel):
    refresh_token: str


class UserUpdateRequest(BaseModel):
    full_name: str | None = Field(default=None, min_length=2, max_length=140)
    phone: str | None = Field(default=None, max_length=32)
    city: str | None = Field(default=None, max_length=120)


class UserResponse(ORMBase):
    id: uuid.UUID
    full_name: str
    email: EmailStr
    phone: str | None
    city: str | None
    is_active: bool
    created_at: datetime


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user: UserResponse | None = None


# --- Uploads ---
class UploadResponse(BaseModel):
    storage_key: str
    original_filename: str
    mime_type: str
    size_bytes: int
    url: str


# --- Conversations & Messages ---
class ConversationCreate(BaseModel):
    title: str = "New Home Design Chat"
    project_id: uuid.UUID | None = None
    active_room_type: str | None = None
    active_model_key: str = "standard"


class AttachmentInput(BaseModel):
    storage_key: str
    original_filename: str = "room.jpg"
    mime_type: str = "image/jpeg"
    size_bytes: int = 0


class AttachmentResponse(ORMBase):
    id: uuid.UUID
    storage_key: str
    original_filename: str
    mime_type: str
    size_bytes: int


class MessageCreate(BaseModel):
    content: str = Field(min_length=1)
    model_profile_key: str = "standard"
    enabled_plugins: list[str] = Field(default_factory=list)
    selected_design_id: uuid.UUID | None = None
    attachments: list[AttachmentInput] = Field(default_factory=list)


class MessageResponse(ORMBase):
    id: uuid.UUID
    conversation_id: uuid.UUID
    role: str
    content: str
    content_type: str
    metadata_json: dict[str, Any] | None = None
    attachments: list[AttachmentResponse] = Field(default_factory=list)
    created_at: datetime


class RoomContextUpdateRequest(BaseModel):
    room_type: str | None = Field(default=None, max_length=60)
    length_ft: float | None = Field(default=None, gt=2, le=80)
    width_ft: float | None = Field(default=None, gt=2, le=80)
    height_ft: float | None = Field(default=None, gt=5, le=24)
    door_count: int | None = Field(default=None, ge=0, le=10)
    window_count: int | None = Field(default=None, gt=-1, le=12)
    opening_deduction_sqft: float | None = Field(default=None, ge=0, le=1500)
    wall_finish: str | None = Field(default=None, max_length=120)
    floor_material: str | None = Field(default=None, max_length=120)
    locked_elements: list[str] | None = None
    dimensions_source: str | None = Field(default=None, max_length=40)
    dimensions_confidence: str | None = Field(default=None, max_length=20)


class ScannedOpeningInput(BaseModel):
    opening_type: str = Field(pattern=r"^(door|window|arch)$")
    width_ft: float = Field(gt=0.5, le=30)
    height_ft: float = Field(gt=0.5, le=20)
    offset_ft: float = Field(default=0.0, ge=0, le=80)


class ScannedWallInput(BaseModel):
    label: str = Field(min_length=1, max_length=32)  # North | East | South | West
    length_ft: float = Field(gt=1, le=80)
    confirmed: bool = False
    image_storage_key: str | None = Field(default=None, max_length=512)
    openings: list[ScannedOpeningInput] = Field(default_factory=list)


class PlacedFurnitureInput(BaseModel):
    product_id: str | None = Field(default=None, max_length=64)
    name: str = Field(min_length=1, max_length=120)
    width_ft: float = Field(gt=0.3, le=30)
    depth_ft: float = Field(gt=0.3, le=30)
    height_ft: float = Field(default=2.5, gt=0.1, le=15)
    x_ft: float = Field(ge=0, le=80)
    z_ft: float = Field(ge=0, le=80)
    color_hex: str | None = Field(default=None, pattern=r"^#[0-9A-Fa-f]{6}$")
    rotated: bool = False


class RoomScanPayload(BaseModel):
    room_type: str = Field(default="Room", max_length=60)
    sensor_type: str = Field(
        default="guided_4wall",
        pattern=r"^(roomplan_lidar|arcore_depth|arcore_plane|guided_4wall)$",
    )
    length_ft: float = Field(gt=2, le=80)
    width_ft: float = Field(gt=2, le=80)
    height_ft: float = Field(default=9.5, gt=5, le=24)
    walls: list[ScannedWallInput] = Field(min_length=1, max_length=12)
    placed_furniture: list[PlacedFurnitureInput] = Field(default_factory=list, max_length=30)
    wall_hex_color: str | None = Field(default=None, pattern=r"^#[0-9A-Fa-f]{6}$")
    notes: str | None = Field(default=None, max_length=500)


class ConversationResponse(ORMBase):
    id: uuid.UUID
    title: str
    project_id: uuid.UUID | None
    active_room_type: str | None
    active_model_key: str
    enabled_plugins_json: list[str] = Field(default_factory=list)
    room_context_json: dict[str, Any] | None = None
    created_at: datetime
    updated_at: datetime


# --- Projects ---
class ProjectCreate(BaseModel):
    name: str = Field(min_length=2, max_length=180)
    property_type: str = "3 BHK Apartment"
    location: str | None = None
    budget_target: float = 0


class ProjectUpdate(BaseModel):
    name: str | None = None
    status: str | None = None
    budget_target: float | None = None
    selected_design_id: uuid.UUID | None = None


class ProjectResponse(ORMBase):
    id: uuid.UUID
    name: str
    property_type: str
    location: str | None
    status: str
    budget_target: float
    selected_design_id: uuid.UUID | None
    created_at: datetime
    updated_at: datetime


# --- Designs ---
class DesignGenerateRequest(BaseModel):
    prompt: str = Field(min_length=3)
    room_type: str = "Living Room"
    project_id: uuid.UUID | None = None
    model_profile_key: str = "creative"
    budget_max: float | None = None


class DesignModifyRequest(BaseModel):
    modification_prompt: str = Field(min_length=3)
    model_profile_key: str = "creative"
    anchor_to_original: bool = True
    edit_mode: str = "redesign"
    search_prompt: str = ""
    control_strength: float = Field(default=0.78, ge=0.35, le=0.95)
    negative_prompt: str = ""


class DesignResponse(ORMBase):
    id: uuid.UUID
    title: str
    room_type: str | None = None
    style_tag: str
    short_description: str
    image_storage_key: str
    source_storage_key: str | None = None
    room_context_json: dict[str, Any] | None = None
    budget_min: float
    budget_max: float
    is_saved: bool
    is_ai_mock: bool


# --- Marketplace & Provider Onboarding ---
ALLOWED_PROVIDER_TYPES = (
    "Furniture",
    "Carpets",
    "Paints",
    "Lighting",
    "Décor",
    "Materials",
)


class SellerCreate(BaseModel):
    business_name: str = Field(min_length=2, max_length=180)
    provider_type: str = Field(default="Furniture", max_length=80)
    city: str = Field(min_length=2, max_length=100)
    contact_email: EmailStr
    phone: str = Field(min_length=10, max_length=32)
    address: str | None = Field(default=None, max_length=255)
    gst_number: str | None = Field(default=None, max_length=32)
    service_areas: list[str] = Field(default_factory=list)
    description: str | None = Field(default=None, max_length=1000)


class SellerUpdate(BaseModel):
    business_name: str | None = Field(default=None, min_length=2, max_length=180)
    provider_type: str | None = Field(default=None, max_length=80)
    city: str | None = Field(default=None, min_length=2, max_length=100)
    phone: str | None = Field(default=None, max_length=32)
    address: str | None = Field(default=None, max_length=255)
    gst_number: str | None = Field(default=None, max_length=32)
    service_areas: list[str] | None = None
    description: str | None = Field(default=None, max_length=1000)


class SellerResponse(ORMBase):
    id: uuid.UUID
    business_name: str
    provider_type: str = "Furniture"
    city: str
    rating: float
    is_verified: bool
    onboarding_status: str = "pending_review"
    phone: str | None = None
    address: str | None = None
    service_areas_json: list[str] | None = None
    description: str | None = None


class ProductCreate(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    category: str = Field(min_length=2, max_length=80)
    brand: str | None = Field(default=None, max_length=120)
    sku: str | None = Field(default=None, max_length=80)
    price: float = Field(gt=0)
    unit_label: str = Field(default="piece", max_length=40)
    availability: str = Field(default="In Stock", max_length=60)
    delivery_estimate: str | None = Field(default="3–7 days", max_length=80)
    description: str = Field(min_length=5, max_length=2000)
    dimensions: str | None = Field(default=None, max_length=120)
    width_cm: float | None = Field(default=None, gt=0)
    depth_cm: float | None = Field(default=None, gt=0)
    height_cm: float | None = Field(default=None, gt=0)
    coverage_sqft: float | None = Field(default=None, gt=0)
    color_finish: str | None = Field(default=None, max_length=120)
    hex_code: str | None = Field(default=None, pattern=r"^#[0-9A-Fa-f]{6}$")
    stock_qty: int | None = Field(default=None, ge=0)
    warranty_months: int | None = Field(default=None, ge=0, le=240)
    moq: int = Field(default=1, ge=1, le=1000)
    material: str | None = Field(default=None, max_length=160)
    specs_json: dict[str, Any] = Field(default_factory=dict)
    image_storage_key: str | None = Field(default=None, max_length=512)
    requires_quote: bool = False


class ProductUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=200)
    category: str | None = Field(default=None, min_length=2, max_length=80)
    brand: str | None = Field(default=None, max_length=120)
    price: float | None = Field(default=None, gt=0)
    unit_label: str | None = Field(default=None, max_length=40)
    availability: str | None = Field(default=None, max_length=60)
    delivery_estimate: str | None = Field(default=None, max_length=80)
    description: str | None = Field(default=None, min_length=5, max_length=2000)
    dimensions: str | None = Field(default=None, max_length=120)
    width_cm: float | None = Field(default=None, gt=0)
    depth_cm: float | None = Field(default=None, gt=0)
    height_cm: float | None = Field(default=None, gt=0)
    coverage_sqft: float | None = Field(default=None, gt=0)
    color_finish: str | None = Field(default=None, max_length=120)
    hex_code: str | None = Field(default=None, pattern=r"^#[0-9A-Fa-f]{6}$")
    stock_qty: int | None = Field(default=None, ge=0)
    warranty_months: int | None = Field(default=None, ge=0, le=240)
    moq: int | None = Field(default=None, ge=1, le=1000)
    material: str | None = Field(default=None, max_length=160)
    specs_json: dict[str, Any] | None = None
    image_storage_key: str | None = Field(default=None, max_length=512)
    requires_quote: bool | None = None
    is_active: bool | None = None


class ProductResponse(ORMBase):
    id: uuid.UUID
    name: str
    category: str
    brand: str | None = None
    sku: str | None = None
    price: float
    currency: str
    unit_label: str = "piece"
    availability: str
    delivery_estimate: str | None
    description: str
    dimensions: str | None
    width_cm: float | None = None
    depth_cm: float | None = None
    height_cm: float | None = None
    coverage_sqft: float | None = None
    color_finish: str | None = None
    hex_code: str | None = None
    stock_qty: int | None = None
    warranty_months: int | None = None
    moq: int = 1
    material: str | None
    specs_json: dict[str, Any] | None = None
    image_storage_key: str | None = None
    image_url: str | None = None
    requires_quote: bool
    is_active: bool = True
    seller: SellerResponse


class ProfessionalCreate(BaseModel):
    full_name: str = Field(min_length=2, max_length=160)
    category: str = Field(min_length=2, max_length=80)
    specialization: str = Field(min_length=3, max_length=180)
    phone: str = Field(min_length=10, max_length=32)
    experience_years: int = Field(default=1, ge=0, le=60)
    service_location: str = Field(min_length=2, max_length=160)
    consultation_charge: float = Field(default=0, ge=0)
    charge_unit: str = Field(default="visit", max_length=40)
    bio: str | None = Field(default=None, max_length=1500)


class ProfessionalResponse(ORMBase):
    id: uuid.UUID
    full_name: str
    category: str
    specialization: str
    experience_years: int
    service_location: str
    consultation_charge: float
    charge_unit: str
    rating: float
    review_count: int
    onboarding_status: str = "pending_review"
    is_verified: bool
    bio: str | None


# --- Plugins & Models ---
class PluginResponse(ORMBase):
    id: uuid.UUID
    key: str
    name: str
    description: str
    icon_name: str
    is_enabled_default: bool


class PluginToggleRequest(BaseModel):
    plugin_key: str
    conversation_id: uuid.UUID | None = None


class ModelProfileResponse(BaseModel):
    key: str
    name: str
    tier_label: str = "Starter"
    badge: str = "Fast"
    description: str
    credits_per_message: int = 1
    free_credit_eligible: bool = True
    requires_paid_credits: bool = False
    performance_score: int = 2
    speed_label: str = "Instant"
    reasoning_label: str = "Good"
    vision_label: str = "Standard"
    min_pack_inr: int = 100
    is_default: bool = False


class SubscribeRequest(BaseModel):
    model_tier_key: str = Field(default="standard", max_length=40)
    plan_key: str | None = Field(default=None, max_length=60)
    custom_amount_inr: int | None = Field(default=None, ge=100, le=50000)


# --- Quotations ---
class QuotationCreate(BaseModel):
    project_id: uuid.UUID
    professional_id: uuid.UUID | None = None
    seller_id: uuid.UUID | None = None
    scope: str = Field(min_length=3, max_length=1000)
    estimated_amount: float = Field(ge=0)


class QuotationResponse(ORMBase):
    id: uuid.UUID
    project_id: uuid.UUID
    professional_id: uuid.UUID | None
    seller_id: uuid.UUID | None
    provider_name: str | None = None
    scope: str
    estimated_amount: float
    status: str
    created_at: datetime


# --- Orders ---
class OrderItemInput(BaseModel):
    product_id: uuid.UUID
    quantity: int = Field(ge=1, le=50)


class OrderCreate(BaseModel):
    project_id: uuid.UUID | None = None
    items: list[OrderItemInput] = Field(min_length=1)


class OrderItemResponse(ORMBase):
    id: uuid.UUID
    product_id: uuid.UUID
    product_name: str | None = None
    seller_id: uuid.UUID
    seller_name: str | None = None
    quantity: int
    unit_price: float


class OrderResponse(ORMBase):
    id: uuid.UUID
    project_id: uuid.UUID | None
    status: str
    total_amount: float
    currency: str
    items: list[OrderItemResponse] = Field(default_factory=list)
    created_at: datetime


# --- Addresses ---
class AddressCreate(BaseModel):
    label: str = Field(default="Home", max_length=60)
    line1: str = Field(min_length=3, max_length=255)
    line2: str | None = Field(default=None, max_length=255)
    city: str = Field(min_length=2, max_length=100)
    state: str = Field(min_length=2, max_length=100)
    postal_code: str = Field(min_length=4, max_length=20)
    is_default: bool = False


class AddressResponse(ORMBase):
    id: uuid.UUID
    label: str
    line1: str
    line2: str | None
    city: str
    state: str
    postal_code: str
    is_default: bool


# --- Milestones ---
class MilestoneCreate(BaseModel):
    title: str = Field(min_length=2, max_length=160)
    subtitle: str | None = Field(default=None, max_length=255)
    sort_order: int = 0


class MilestoneUpdate(BaseModel):
    title: str | None = None
    subtitle: str | None = None
    is_completed: bool | None = None


class MilestoneResponse(ORMBase):
    id: uuid.UUID
    project_id: uuid.UUID
    title: str
    subtitle: str | None
    sort_order: int
    is_completed: bool


# --- Design Save Toggle ---
class DesignSaveToggle(BaseModel):
    is_saved: bool


class DesignGenerateRequestV2(DesignGenerateRequest):
    reference_storage_key: str | None = None
    style_hint: str = ""
    edit_mode: str = "redesign"
    search_prompt: str = ""
    negative_prompt: str = ""
    control_strength: float = Field(default=0.78, ge=0.35, le=0.95)


class PaintPreviewRequest(BaseModel):
    reference_storage_key: str
    mask_storage_key: str
    hex_code: str = Field(pattern=r"^#[0-9A-Fa-f]{6}$")
    finish: str = Field(default="matte", pattern=r"^(matte|eggshell|satin)$")
    strength: float = Field(default=0.88, ge=0.25, le=0.98)
    title: str = Field(default="Wall Paint Preview", max_length=120)
    project_id: uuid.UUID | None = None


class MaskedEditRequest(BaseModel):
    reference_storage_key: str
    mask_storage_key: str
    mode: str = Field(default="erase", pattern=r"^(erase|inpaint)$")
    prompt: str = Field(default="", max_length=600)
    negative_prompt: str = Field(default="", max_length=400)
    project_id: uuid.UUID | None = None


class AdminReviewRequest(BaseModel):
    action: str = Field(pattern=r"^(approve|reject)$")


# --- Trust Flows: Swatch Box / Showroom Visit + Order QC & Snag Freeze ---
class SwatchBookingCreate(BaseModel):
    product_id: uuid.UUID | None = None
    seller_id: uuid.UUID | None = None
    booking_type: str = Field(default="swatch_box", pattern=r"^(swatch_box|showroom_visit)$")
    delivery_address: str | None = Field(default=None, max_length=300)
    scheduled_date: str | None = Field(default=None, max_length=40)
    notes: str | None = Field(default=None, max_length=500)


class OrderQcProofRequest(BaseModel):
    qc_media_key: str | None = Field(default=None, max_length=512)
    qc_notes: str = Field(min_length=3, max_length=600)


class OrderSnagReportRequest(BaseModel):
    snag_note: str = Field(min_length=5, max_length=600)
    snag_photo_key: str | None = Field(default=None, max_length=512)
