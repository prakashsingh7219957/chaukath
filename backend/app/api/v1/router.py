"""FastAPI v1 routers — JWT protected, grounded in PostgreSQL & AWS Bedrock only."""

import csv
from datetime import datetime, timedelta, timezone
from decimal import Decimal
import io
import logging
import re
import secrets
from typing import Any
import uuid

from fastapi import APIRouter, Depends, File, Header, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse, PlainTextResponse
from sqlalchemy import select
from sqlalchemy.orm import Session, joinedload

from app.core.config import settings
from app.core.database import get_db
from app.core.security import (
    create_access_token,
    create_refresh_token,
    decode_token,
    get_current_user,
    hash_password,
    verify_password,
)
from app.models import (
    Conversation,
    CreditTransaction,
    Design,
    DesignVersion,
    Message,
    MessageAttachment,
    ModelProfile,
    Order,
    OrderItem,
    OtpCode,
    Plugin,
    Product,
    Professional,
    Project,
    ProjectMilestone,
    Quotation,
    Seller,
    Subscription,
    SwatchBooking,
    User,
    UserAddress,
    WishlistItem,
)
from app.schemas import (
    ALLOWED_PROVIDER_TYPES,
    AddressCreate,
    AddressResponse,
    AdminReviewRequest,
    ConversationCreate,
    ConversationResponse,
    DesignGenerateRequestV2,
    DesignModifyRequest,
    DesignResponse,
    DesignSaveToggle,
    LoginRequest,
    MaskedEditRequest,
    MessageCreate,
    MessageResponse,
    MilestoneCreate,
    MilestoneResponse,
    MilestoneUpdate,
    ModelProfileResponse,
    OrderCreate,
    OrderQcProofRequest,
    OrderResponse,
    OrderSnagReportRequest,
    OtpSendRequest,
    OtpSendResponse,
    OtpVerifyRequest,
    PaintPreviewRequest,
    PluginResponse,
    PluginToggleRequest,
    ProductCreate,
    ProductResponse,
    ProductUpdate,
    ProfessionalCreate,
    ProfessionalResponse,
    ProjectCreate,
    ProjectResponse,
    ProjectUpdate,
    QuotationCreate,
    QuotationResponse,
    RefreshRequest,
    RegisterRequest,
    RoomContextUpdateRequest,
    RoomScanPayload,
    SellerCreate,
    SellerResponse,
    SellerUpdate,
    SubscribeRequest,
    SwatchBookingCreate,
    TokenResponse,
    UploadResponse,
    UserResponse,
    UserUpdateRequest,
)
from app.services.ai_orchestrator import get_ai_orchestrator
from app.services.billing import (
    activate_subscription,
    calculate_chat_charge,
    calculate_image_charge,
    charge_model_wallet,
    check_wallet_affordability,
    ensure_user_wallets,
    find_paid_wallet_for_render,
    get_taxonomy_entry,
    grant_signup_bonus_if_missing,
    list_public_model_profiles,
    list_public_plans,
    list_public_plans_by_model,
    normalize_tier_key,
    resolve_plan_or_custom,
    sanitize_public_metadata,
    serialize_billing_summary,
)
from app.services.image_gen import image_generator
from app.services.room_math import compute_room_areas, evaluate_product_fit, merge_room_context
from app.services.storage import (
    detect_and_validate_image,
    storage_service,
    verify_storage_signature,
)

logger = logging.getLogger(__name__)
api_router = APIRouter()


def _serialize_seller(s: Seller) -> dict[str, Any]:
    return {
        "id": str(s.id),
        "business_name": s.business_name,
        "provider_type": s.provider_type or "Furniture",
        "city": s.city,
        "rating": float(s.rating),
        "is_verified": s.is_verified,
        "onboarding_status": s.onboarding_status or "pending_review",
        "phone": s.phone,
        "address": s.address,
        "service_areas_json": s.service_areas_json or [],
        "description": s.description,
    }


def _serialize_product(p: Product) -> dict[str, Any]:
    img_url = (
        storage_service.get_public_url(p.image_storage_key)
        if p.image_storage_key
        else None
    )
    return {
        "id": str(p.id),
        "name": p.name,
        "category": p.category,
        "brand": p.brand,
        "sku": p.sku,
        "price": float(p.price),
        "currency": p.currency,
        "unit_label": p.unit_label or "piece",
        "availability": p.availability,
        "delivery_estimate": p.delivery_estimate,
        "description": p.description,
        "dimensions": p.dimensions,
        "width_cm": p.width_cm,
        "depth_cm": p.depth_cm,
        "height_cm": p.height_cm,
        "coverage_sqft": p.coverage_sqft,
        "color_finish": p.color_finish,
        "hex_code": p.hex_code,
        "stock_qty": p.stock_qty,
        "warranty_months": p.warranty_months,
        "moq": p.moq or 1,
        "material": p.material,
        "specs_json": p.specs_json or {},
        "image_storage_key": p.image_storage_key,
        "image_url": img_url,
        "requires_quote": p.requires_quote,
        "is_active": p.is_active,
        "seller": _serialize_seller(p.seller),
    }


def _serialize_pro(pro: Professional) -> dict[str, Any]:
    return {
        "id": str(pro.id),
        "full_name": pro.full_name,
        "category": pro.category,
        "specialization": pro.specialization,
        "experience_years": pro.experience_years,
        "service_location": pro.service_location,
        "consultation_charge": float(pro.consultation_charge),
        "charge_unit": pro.charge_unit,
        "rating": float(pro.rating),
        "review_count": pro.review_count,
        "onboarding_status": pro.onboarding_status or "pending_review",
        "is_verified": pro.is_verified,
        "bio": pro.bio,
    }


def _serialize_design(d: Design) -> dict[str, Any]:
    url = (
        storage_service.get_public_url(d.image_storage_key)
        if not d.image_storage_key.startswith("samples/")
        else None
    )
    source_url = (
        storage_service.get_public_url(d.source_storage_key)
        if d.source_storage_key and not d.source_storage_key.startswith("samples/")
        else None
    )
    return {
        "id": str(d.id),
        "title": d.title,
        "room_type": d.room_type or "Room",
        "style_tag": d.style_tag,
        "short_description": d.short_description,
        "image_storage_key": d.image_storage_key,
        "image_url": url,
        "source_storage_key": d.source_storage_key,
        "source_image_url": source_url,
        "room_context_json": d.room_context_json,
        "budget_min": float(d.budget_min),
        "budget_max": float(d.budget_max),
        "is_saved": d.is_saved,
        "is_ai_mock": d.is_ai_mock,
    }


def _serialize_order(order: Order, db: Session) -> dict[str, Any]:
    items_out = []
    for item in order.items:
        prod = db.get(Product, item.product_id)
        seller = db.get(Seller, item.seller_id)
        items_out.append(
            {
                "id": str(item.id),
                "product_id": str(item.product_id),
                "product_name": prod.name if prod else None,
                "seller_id": str(item.seller_id),
                "seller_name": seller.business_name if seller else None,
                "quantity": item.quantity,
                "unit_price": float(item.unit_price),
            }
        )
    return {
        "id": str(order.id),
        "project_id": str(order.project_id) if order.project_id else None,
        "status": order.status,
        "escrow_status": order.escrow_status or "pending_payment",
        "qc_media_key": order.qc_media_key,
        "qc_media_url": (
            storage_service.get_public_url(order.qc_media_key)
            if order.qc_media_key
            else None
        ),
        "qc_notes": order.qc_notes,
        "snag_note": order.snag_note,
        "snag_photo_key": order.snag_photo_key,
        "snag_photo_url": (
            storage_service.get_public_url(order.snag_photo_key)
            if order.snag_photo_key
            else None
        ),
        "warranty_months": order.warranty_months or 12,
        "total_amount": float(order.total_amount),
        "currency": order.currency,
        "items": items_out,
        "created_at": order.created_at.isoformat(),
    }


def _serialize_swatch_booking(b: SwatchBooking, db: Session) -> dict[str, Any]:
    prod = db.get(Product, b.product_id) if b.product_id else None
    seller = db.get(Seller, b.seller_id) if b.seller_id else None
    return {
        "id": str(b.id),
        "product_id": str(b.product_id) if b.product_id else None,
        "product_name": prod.name if prod else None,
        "seller_id": str(b.seller_id) if b.seller_id else None,
        "seller_name": seller.business_name if seller else None,
        "seller_city": seller.city if seller else None,
        "booking_type": b.booking_type,
        "fee_amount": float(b.fee_amount),
        "refundable_credit": bool(b.refundable_credit),
        "delivery_address": b.delivery_address,
        "scheduled_date": b.scheduled_date,
        "qr_checkin_code": b.qr_checkin_code,
        "status": b.status,
        "notes": b.notes,
        "created_at": b.created_at.isoformat(),
    }


def _generate_qr_checkin_code(db: Session) -> str:
    alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    for _ in range(10):
        code = "CHK-" + "".join(secrets.choice(alphabet) for _ in range(5))
        if not db.scalar(
            select(SwatchBooking.id).where(SwatchBooking.qr_checkin_code == code)
        ):
            return code
    raise HTTPException(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        detail="Could not generate unique check-in code.",
    )


def _serialize_quotation(q: Quotation, db: Session) -> dict[str, Any]:
    provider_name = None
    if q.professional_id:
        pro = db.get(Professional, q.professional_id)
        provider_name = pro.full_name if pro else None
    elif q.seller_id:
        sel = db.get(Seller, q.seller_id)
        provider_name = sel.business_name if sel else None
    return {
        "id": str(q.id),
        "project_id": str(q.project_id),
        "professional_id": str(q.professional_id) if q.professional_id else None,
        "seller_id": str(q.seller_id) if q.seller_id else None,
        "provider_name": provider_name,
        "scope": q.scope,
        "estimated_amount": float(q.estimated_amount),
        "status": q.status,
        "created_at": q.created_at.isoformat(),
    }


# --- Auth (Phone + OTP primary, existing JWT lifecycle retained) ---
auth_router = APIRouter(prefix="/auth", tags=["Authentication"])


def _normalize_phone(raw: str) -> str:
    digits = re.sub(r"\D", "", raw or "")
    if len(digits) == 10:
        return f"+91{digits}"
    if len(digits) == 11 and digits.startswith("0"):
        return f"+91{digits[1:]}"
    if len(digits) == 12 and digits.startswith("91"):
        return f"+{digits}"
    if 10 <= len(digits) <= 15:
        return f"+{digits}"
    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail="Enter a valid 10-digit mobile number.",
    )


@auth_router.post("/otp/send", response_model=OtpSendResponse)
def send_otp(
    payload: OtpSendRequest, db: Session = Depends(get_db)
) -> OtpSendResponse:
    phone = _normalize_phone(payload.phone)
    # Basic cooldown rate limit: reject repeated OTP requests within 30 seconds
    latest = db.scalar(
        select(OtpCode)
        .where(OtpCode.phone == phone)
        .order_by(OtpCode.created_at.desc())
        .limit(1)
    )
    if latest and latest.created_at:
        created_utc = (
            latest.created_at
            if latest.created_at.tzinfo
            else latest.created_at.replace(tzinfo=timezone.utc)
        )
        elapsed = (datetime.now(timezone.utc) - created_utc).total_seconds()
        if elapsed < 30 and settings.otp_mode.strip().lower() != "dev":
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Please wait 30 seconds before requesting another OTP.",
            )

    # Invalidate any earlier unused OTPs for this phone number
    old_rows = list(
        db.scalars(
            select(OtpCode).where(
                OtpCode.phone == phone, OtpCode.is_used.is_(False)
            )
        ).all()
    )
    for r in old_rows:
        r.is_used = True

    code = f"{secrets.randbelow(1_000_000):06d}"
    expires_at = datetime.now(timezone.utc) + timedelta(
        minutes=settings.otp_expire_minutes
    )
    db.add(
        OtpCode(
            phone=phone,
            code_hash=hash_password(code),
            attempts=0,
            is_used=False,
            expires_at=expires_at.isoformat(),
        )
    )
    db.commit()

    is_dev = settings.otp_mode.strip().lower() == "dev"
    if is_dev:
        logger.warning("[DEV OTP] Phone %s -> OTP %s (no SMS gateway configured)", phone, code)
        msg = "Test OTP generated (connect an SMS gateway in production)."
    else:
        msg = f"OTP sent to {phone}."

    return OtpSendResponse(
        phone=phone,
        expires_in_seconds=settings.otp_expire_minutes * 60,
        delivery_mode="dev" if is_dev else "sms",
        dev_otp=code if is_dev else None,
        message=msg,
    )


@auth_router.post("/otp/verify", response_model=TokenResponse)
def verify_otp(
    payload: OtpVerifyRequest, db: Session = Depends(get_db)
) -> TokenResponse:
    phone = _normalize_phone(payload.phone)
    otp_row = db.scalar(
        select(OtpCode)
        .where(OtpCode.phone == phone, OtpCode.is_used.is_(False))
        .order_by(OtpCode.created_at.desc())
        .limit(1)
    )
    if not otp_row:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No active OTP found. Please request a new code.",
        )
    expires_at = datetime.fromisoformat(otp_row.expires_at)
    if datetime.now(timezone.utc) > expires_at:
        otp_row.is_used = True
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="OTP expired. Please request a new code.",
        )
    if otp_row.attempts >= settings.otp_max_attempts:
        otp_row.is_used = True
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many wrong attempts. Please request a new OTP.",
        )
    if not verify_password(payload.otp.strip(), otp_row.code_hash):
        otp_row.attempts += 1
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid OTP. Please try again.",
        )

    # Mark OTP consumed so it cannot be replayed
    otp_row.is_used = True

    # Find existing user by phone or auto-create account
    user = db.scalar(select(User).where(User.phone == phone))
    if not user:
        digits = re.sub(r"\D", "", phone)
        user = User(
            full_name=f"User {digits[-4:]}",
            email=f"{digits}@phone.chaukath.in",
            phone=phone,
            password_hash=hash_password(secrets.token_urlsafe(32)),
            is_active=True,
            free_credits_balance=int(settings.free_starter_credits),
            paid_credits_balance=0,
            subscription_tier="free",
            subscription_status="active",
        )
        db.add(user)
        db.flush()
    grant_signup_bonus_if_missing(db, user)
    db.commit()
    db.refresh(user)

    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This account has been deactivated.",
        )

    return TokenResponse(
        access_token=create_access_token(str(user.id)),
        refresh_token=create_refresh_token(str(user.id)),
        user=UserResponse.model_validate(user),
    )


@auth_router.post(
    "/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED
)
def register(payload: RegisterRequest, db: Session = Depends(get_db)) -> TokenResponse:
    required_code = (settings.invite_code or "").strip()
    if required_code and (payload.invite_code or "").strip() != required_code:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Valid invite code required to register.",
        )
    normalized_email = payload.email.lower().strip()
    if db.scalar(select(User).where(User.email == normalized_email)):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email already exists.",
        )
    user = User(
        full_name=payload.full_name.strip(),
        email=normalized_email,
        phone=payload.phone.strip() if payload.phone else None,
        city=payload.city.strip() if payload.city else None,
        password_hash=hash_password(payload.password),
        free_credits_balance=int(settings.free_starter_credits),
        paid_credits_balance=0,
        subscription_tier="free",
        subscription_status="active",
    )
    db.add(user)
    db.flush()
    grant_signup_bonus_if_missing(db, user)
    db.commit()
    db.refresh(user)
    return TokenResponse(
        access_token=create_access_token(str(user.id)),
        refresh_token=create_refresh_token(str(user.id)),
        user=UserResponse.model_validate(user),
    )


@auth_router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)) -> TokenResponse:
    user = db.scalar(select(User).where(User.email == payload.email.lower().strip()))
    if not user or not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password.",
        )
    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This account has been deactivated.",
        )
    return TokenResponse(
        access_token=create_access_token(str(user.id)),
        refresh_token=create_refresh_token(str(user.id)),
        user=UserResponse.model_validate(user),
    )


@auth_router.post("/refresh", response_model=TokenResponse)
def refresh_tokens(
    payload: RefreshRequest, db: Session = Depends(get_db)
) -> TokenResponse:
    decoded = decode_token(payload.refresh_token)
    if not decoded or decoded.get("type") != "refresh" or not decoded.get("sub"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired refresh token.",
        )
    try:
        user_uuid = uuid.UUID(str(decoded["sub"]))
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid refresh token subject.",
        ) from exc

    user = db.get(User, user_uuid)
    if not user or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User no longer active.",
        )
    return TokenResponse(
        access_token=create_access_token(str(user.id)),
        refresh_token=create_refresh_token(str(user.id)),
        user=UserResponse.model_validate(user),
    )


@auth_router.get("/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)) -> User:
    return current_user


@auth_router.patch("/me", response_model=UserResponse)
def update_me(
    payload: UserUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> User:
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(current_user, field, value.strip() if isinstance(value, str) else value)
    db.commit()
    db.refresh(current_user)
    return current_user


# --- Addresses ---
addresses_router = APIRouter(prefix="/addresses", tags=["Addresses"])


@addresses_router.get("", response_model=list[AddressResponse])
def list_addresses(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[UserAddress]:
    return list(
        db.scalars(
            select(UserAddress)
            .where(UserAddress.user_id == current_user.id)
            .order_by(UserAddress.is_default.desc(), UserAddress.created_at.desc())
        ).all()
    )


@addresses_router.post(
    "", response_model=AddressResponse, status_code=status.HTTP_201_CREATED
)
def create_address(
    payload: AddressCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UserAddress:
    if payload.is_default:
        for existing in db.scalars(
            select(UserAddress).where(UserAddress.user_id == current_user.id)
        ).all():
            existing.is_default = False
    addr = UserAddress(user_id=current_user.id, **payload.model_dump())
    db.add(addr)
    db.commit()
    db.refresh(addr)
    return addr


@addresses_router.delete("/{address_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_address(
    address_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    addr = db.get(UserAddress, address_id)
    if not addr or addr.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Address not found.")
    db.delete(addr)
    db.commit()


# --- Local Image Uploads (NO AWS S3) ---
uploads_router = APIRouter(prefix="/uploads", tags=["Uploads"])


@uploads_router.post(
    "", response_model=UploadResponse, status_code=status.HTTP_201_CREATED
)
async def upload_image(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
) -> UploadResponse:
    raw = await file.read()
    max_bytes = settings.max_upload_size_mb * 1024 * 1024
    if not raw or len(raw) > max_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Image must be between 1 byte and {settings.max_upload_size_mb} MB.",
        )
    try:
        detected_mime, _w, _h = detect_and_validate_image(raw)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    storage_key = storage_service.save_bytes(
        content=raw,
        filename=file.filename or "room.jpg",
        content_type=detected_mime,
    )
    return UploadResponse(
        storage_key=storage_key,
        original_filename=file.filename or "room.jpg",
        mime_type=detected_mime,
        size_bytes=len(raw),
        url=storage_service.get_public_url(storage_key),
    )


@uploads_router.get("/{storage_key}")
def get_uploaded_image(
    storage_key: str,
    exp: int | None = Query(default=None),
    sig: str | None = Query(default=None),
    authorization: str | None = Header(default=None),
) -> FileResponse:
    authorized = verify_storage_signature(storage_key, exp, sig)
    if not authorized and authorization and authorization.lower().startswith("bearer "):
        token = authorization.split(" ", 1)[1].strip()
        decoded = decode_token(token)
        authorized = bool(decoded and decoded.get("type") == "access" and decoded.get("sub"))
    if not authorized:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Signed URL or valid Bearer token required to access uploaded images.",
        )
    try:
        path = storage_service.resolve_path(storage_key)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except FileNotFoundError as exc:
        raise HTTPException(status_code=404, detail="Image not found.") from exc
    return FileResponse(path)


# --- Conversations ---
conversations_router = APIRouter(prefix="/conversations", tags=["Conversations"])


@conversations_router.post(
    "", response_model=ConversationResponse, status_code=status.HTTP_201_CREATED
)
def create_conversation(
    payload: ConversationCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Conversation:
    if payload.project_id:
        proj = db.get(Project, payload.project_id)
        if not proj or proj.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Project not found.")

    conv = Conversation(
        user_id=current_user.id,
        project_id=payload.project_id,
        title=payload.title,
        active_room_type=payload.active_room_type,
        active_model_key=payload.active_model_key,
    )
    db.add(conv)
    db.commit()
    db.refresh(conv)
    return conv


@conversations_router.get("", response_model=list[ConversationResponse])
def list_conversations(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[Conversation]:
    stmt = (
        select(Conversation)
        .where(Conversation.user_id == current_user.id)
        .order_by(Conversation.updated_at.desc())
    )
    return list(db.scalars(stmt).all())


@conversations_router.get("/{conversation_id}", response_model=dict[str, Any])
def get_conversation(
    conversation_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    conv = db.get(Conversation, conversation_id)
    if not conv or conv.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Conversation not found.")
    messages = list(
        db.scalars(
            select(Message)
            .options(joinedload(Message.attachments))
            .where(Message.conversation_id == conversation_id)
            .order_by(Message.created_at.asc())
        )
        .unique()
        .all()
    )
    return {
        "conversation": ConversationResponse.model_validate(conv),
        "messages": [
            {
                "id": str(m.id),
                "conversation_id": str(m.conversation_id),
                "role": m.role,
                "content": m.content,
                "content_type": m.content_type,
                "metadata_json": sanitize_public_metadata(
                    _refresh_signed_urls_in_meta(m.metadata_json)
                ),
                "attachments": [
                    {
                        "id": str(a.id),
                        "storage_key": a.storage_key,
                        "original_filename": a.original_filename,
                        "mime_type": a.mime_type,
                        "size_bytes": a.size_bytes,
                        "url": storage_service.get_public_url(a.storage_key),
                    }
                    for a in m.attachments
                ],
                "created_at": m.created_at.isoformat(),
            }
            for m in messages
        ],
    }


def _refresh_signed_urls_in_meta(meta: dict[str, Any] | None) -> dict[str, Any] | None:
    if not isinstance(meta, dict):
        return meta
    updated = dict(meta)
    designs = updated.get("designs")
    if isinstance(designs, list):
        refreshed = []
        for d in designs:
            if isinstance(d, dict) and d.get("image_storage_key"):
                dc = dict(d)
                key = str(dc["image_storage_key"])
                if not key.startswith("samples/"):
                    dc["image_url"] = storage_service.get_public_url(key)
                if dc.get("source_storage_key"):
                    skey = str(dc["source_storage_key"])
                    if not skey.startswith("samples/"):
                        dc["source_image_url"] = storage_service.get_public_url(skey)
                refreshed.append(dc)
            else:
                refreshed.append(d)
        updated["designs"] = refreshed
    products = updated.get("products")
    if isinstance(products, list):
        refreshed_p = []
        for p in products:
            if isinstance(p, dict) and p.get("image_storage_key"):
                pc = dict(p)
                pc["image_url"] = storage_service.get_public_url(str(pc["image_storage_key"]))
                refreshed_p.append(pc)
            else:
                refreshed_p.append(p)
        updated["products"] = refreshed_p
    ov_key = updated.get("room_overview_storage_key")
    if isinstance(ov_key, str) and ov_key:
        updated["room_overview_url"] = storage_service.get_public_url(ov_key)
    return updated


@conversations_router.patch("/{conversation_id}/room-context", response_model=ConversationResponse)
def update_room_context(
    conversation_id: uuid.UUID,
    payload: RoomContextUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Conversation:
    conv = db.get(Conversation, conversation_id)
    if not conv or conv.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Conversation not found.")
    updates = payload.model_dump(exclude_unset=True)
    if any(k in updates for k in ("length_ft", "width_ft", "height_ft")):
        updates.setdefault("dimensions_source", "user_provided")
        updates.setdefault("dimensions_confidence", "high")
    merged = merge_room_context(conv.room_context_json, updates)
    conv.room_context_json = merged
    if merged.get("room_type"):
        conv.active_room_type = str(merged["room_type"])[:60]
    db.commit()
    db.refresh(conv)
    return conv


@conversations_router.post("/{conversation_id}/room-scan", response_model=dict[str, Any])
def save_room_scan(
    conversation_id: uuid.UUID,
    payload: RoomScanPayload,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Persist structured Option-C room scan (ARCore, RoomPlan LiDAR, or guided 4-wall)."""
    conv = db.get(Conversation, conversation_id)
    if not conv or conv.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Conversation not found.")

    serialized_walls: list[dict[str, Any]] = []
    door_cnt = 0
    win_cnt = 0
    for w in payload.walls:
        if w.image_storage_key:
            try:
                storage_service.resolve_path(w.image_storage_key)
            except (ValueError, FileNotFoundError) as exc:
                raise HTTPException(
                    status_code=400,
                    detail=f"Wall photo not found: {w.image_storage_key}",
                ) from exc
        ops = []
        for op in w.openings:
            if op.opening_type == "door":
                door_cnt += 1
            elif op.opening_type == "window":
                win_cnt += 1
            ops.append(op.model_dump())
        serialized_walls.append(
            {
                "label": w.label.strip(),
                "length_ft": round(w.length_ft, 2),
                "confirmed": bool(w.confirmed or w.image_storage_key),
                "image_storage_key": w.image_storage_key,
                "openings": ops,
            }
        )

    confidence = (
        "high"
        if payload.sensor_type == "roomplan_lidar"
        else ("medium" if payload.sensor_type == "arcore_depth" else "high")
    )
    incoming = {
        "room_type": payload.room_type.strip(),
        "length_ft": round(payload.length_ft, 2),
        "width_ft": round(payload.width_ft, 2),
        "height_ft": round(payload.height_ft, 2),
        "door_count": door_cnt,
        "window_count": win_cnt,
        "dimensions_source": "user_provided",
        "dimensions_confidence": confidence,
        "scan_sensor": payload.sensor_type,
        "walls": serialized_walls,
        "placed_furniture": [f.model_dump() for f in payload.placed_furniture],
    }
    if payload.wall_hex_color:
        incoming["wall_finish"] = payload.wall_hex_color.upper()
    # Merge cleanly preserving user notes / existing metadata
    merged = merge_room_context(conv.room_context_json, incoming)
    conv.room_context_json = merged
    conv.active_room_type = payload.room_type.strip()[:60]
    db.commit()
    db.refresh(conv)
    return {
        "conversation_id": str(conv.id),
        "room_context": merged,
    }


@conversations_router.post(
    "/{conversation_id}/messages", response_model=MessageResponse
)
def send_message(
    conversation_id: uuid.UUID,
    payload: MessageCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Message:
    conv = db.get(Conversation, conversation_id)
    if not conv or conv.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Conversation not found.")

    # Enforce per-model wallet eligibility BEFORE spending any AWS Bedrock tokens
    tier_entry = get_taxonomy_entry(payload.model_profile_key)
    norm_tier = tier_entry["key"]
    wallets = ensure_user_wallets(db, current_user)
    check_wallet_affordability(
        wallets,
        norm_tier,
        int(tier_entry["credits_per_message"]),
    )

    prior_rows = list(
        db.scalars(
            select(Message)
            .where(Message.conversation_id == conversation_id)
            .order_by(Message.created_at.asc())
        ).all()
    )
    history = [{"role": m.role, "content": m.content} for m in prior_rows]

    user_msg = Message(
        conversation_id=conversation_id,
        role="user",
        content=payload.content,
        content_type="text",
    )
    db.add(user_msg)
    db.flush()

    attachment_dicts: list[dict[str, str]] = []
    for att in payload.attachments:
        try:
            storage_service.resolve_path(att.storage_key)
        except (ValueError, FileNotFoundError) as exc:
            db.rollback()
            raise HTTPException(
                status_code=400, detail=f"Uploaded image not found: {att.storage_key}"
            ) from exc
        db.add(
            MessageAttachment(
                message_id=user_msg.id,
                storage_key=att.storage_key,
                original_filename=att.original_filename,
                mime_type=att.mime_type,
                size_bytes=att.size_bytes,
            )
        )
        attachment_dicts.append(
            {"storage_key": att.storage_key, "mime_type": att.mime_type}
        )

    # Load real active PostgreSQL catalog to ground Qwen3 structured JSON outputs
    catalog_products = [
        _serialize_product(p)
        for p in db.scalars(
            select(Product)
            .options(joinedload(Product.seller))
            .where(Product.is_active.is_(True))
            .limit(40)
        ).all()
    ]
    catalog_pros = [
        _serialize_pro(pro)
        for pro in db.scalars(select(Professional).limit(25)).all()
    ]

    # Look up whether this conversation already has an uploaded room photo
    prior_att = db.scalar(
        select(MessageAttachment)
        .join(Message, MessageAttachment.message_id == Message.id)
        .where(Message.conversation_id == conversation_id)
        .order_by(MessageAttachment.created_at.desc())
        .limit(1)
    )
    has_prior_photo = prior_att is not None

    orchestrator = get_ai_orchestrator()
    try:
        ai_result = orchestrator.generate_reply(
            prompt=payload.content,
            model_profile_key=payload.model_profile_key,
            enabled_plugins=payload.enabled_plugins,
            history=history,
            attachments=attachment_dicts,
            catalog_products=catalog_products,
            catalog_professionals=catalog_pros,
            has_prior_photo=has_prior_photo,
            prior_photo_key=prior_att.storage_key if prior_att else None,
            room_context=conv.room_context_json,
        )
    except RuntimeError as exc:
        db.commit()
        raise HTTPException(status_code=502, detail=str(exc)) from exc

    meta = dict(ai_result.get("metadata_json") or {})
    content_type = ai_result["content_type"]

    # Meter chat turn using actual Bedrock token usage * 1.20 markup (20% margin)
    chat_charge = calculate_chat_charge(norm_tier, meta.get("usage"))
    charge_model_wallet(
        db,
        current_user,
        wallets,
        wallet_key=norm_tier,
        tx_type="ai_chat",
        charge=chat_charge,
        note=f"{tier_entry['name']} chat turn",
        reference_id=str(conversation_id),
    )
    meta["credits_charged"] = chat_charge["credits"]

    # Persist extracted/updated room dimensions & fixed elements on the conversation
    if isinstance(meta.get("room_context"), dict) and meta["room_context"]:
        conv.room_context_json = merge_room_context(
            conv.room_context_json, meta["room_context"]
        )
        meta["room_context"] = conv.room_context_json
        if conv.room_context_json.get("room_type"):
            conv.active_room_type = str(conv.room_context_json["room_type"])[:60]

    # If user uploaded 2+ room photos, try OpenCV panorama stitch first, else labeled Multi-View Sheet (₹0 cost)
    overview_storage_key: str | None = None
    if len(attachment_dicts) >= 2:
        try:
            from app.services.room_collage import stitch_or_combine_room_views

            raw_list = [storage_service.read_bytes(a["storage_key"]) for a in attachment_dicts[:6]]
            sheet_bytes, ov_mode, ov_note = stitch_or_combine_room_views(raw_list)
            fname = "room_panorama.jpg" if ov_mode == "panorama" else "room_multiview.jpg"
            overview_storage_key = storage_service.save_bytes(
                content=sheet_bytes,
                filename=fname,
                content_type="image/jpeg",
            )
            meta["room_overview_storage_key"] = overview_storage_key
            meta["room_overview_url"] = storage_service.get_public_url(overview_storage_key)
            meta["room_overview_mode"] = ov_mode
            meta["room_overview_note"] = ov_note
        except Exception as exc:
            logger.warning("Could not stitch/combine room views: %s", exc)

    # Auto-trigger real Bedrock interior image render ONLY when Qwen/Claude requests it AND photo exists
    ref_key = (
        attachment_dicts[0]["storage_key"]
        if attachment_dicts
        else (prior_att.storage_key if prior_att else None)
    )
    if (
        meta.get("should_generate_designs")
        and settings.ai_provider.strip().lower() == "bedrock"
        and ref_key
    ):
        img_charge = calculate_image_charge()
        render_wallet = find_paid_wallet_for_render(
            wallets, norm_tier, int(img_charge["credits"]), allow_core_free=True
        )
        if render_wallet is None:
            meta["should_generate_designs"] = False
            meta["image_gen_error"] = "paid_plan_required"
            ai_result["content"] = (
                ai_result["content"]
                + f"\n\n(AI visual concept renders cost {img_charge['credits']} credits. "
                "Top up Core, Pro, or Max starting at ₹100 to generate more renders.)"
            )
        else:
            img_charge["free_eligible"] = render_wallet.model_tier_key == "standard"
            design_prompt = meta.get("design_prompt") or payload.content
            cb = meta.get("cost_breakdown") if isinstance(meta.get("cost_breakdown"), dict) else None
            b_min = float(cb["total_min"]) if cb and cb.get("total_min") else 0.0
            b_max = float(cb["total_max"]) if cb and cb.get("total_max") else 0.0
            room_label = (conv.active_room_type or "Room").title()
            try:
                render = image_generator.generate_interior_image(
                    prompt=design_prompt,
                    style_hint="",
                    reference_storage_key=ref_key,
                    control_strength=float(meta.get("control_strength", 0.84)),
                    edit_mode=meta.get("image_edit_mode", "redesign"),
                    search_prompt=meta.get("search_prompt", ""),
                    negative_prompt=meta.get("negative_prompt", ""),
                )
                design = Design(
                    user_id=current_user.id,
                    conversation_id=conv.id,
                    project_id=conv.project_id,
                    room_type=room_label,
                    title=f"{room_label} Concept",
                    style_tag="Replace" if meta.get("image_edit_mode") == "replace" else "Redesign",
                    short_description=design_prompt[:200],
                    image_storage_key=render["storage_key"],
                    source_storage_key=ref_key,
                    room_context_json=conv.room_context_json,
                    budget_min=b_min,
                    budget_max=b_max,
                    is_ai_mock=False,
                )
                db.add(design)
                db.flush()
                db.add(
                    DesignVersion(
                        design_id=design.id,
                        version_number=1,
                        modification_prompt=design_prompt,
                        image_storage_key=render["storage_key"],
                        spec_json={
                            "model_id": render["model_id"],
                            "edit_mode": meta.get("image_edit_mode", "redesign"),
                            "control_strength": meta.get("control_strength", 0.84),
                        },
                    )
                )
                charge_model_wallet(
                    db,
                    current_user,
                    wallets,
                    wallet_key=render_wallet.model_tier_key,
                    tx_type="image_render",
                    charge=img_charge,
                    note=f"{room_label} visual concept render",
                    reference_id=str(design.id),
                )
                meta["credits_charged"] = int(meta.get("credits_charged", 0)) + int(
                    img_charge["credits"]
                )
                meta["designs"] = [_serialize_design(design)]
                content_type = "design_options"
            except Exception as exc:
                logger.warning("Inline Bedrock image gen failed: %s", exc)
                meta["image_gen_error"] = str(exc)
                ai_result["content"] = (
                    ai_result["content"]
                    + "\n\n(Note: I couldn't render the image preview just now — please retry in a moment.)"
                )
    elif meta.get("should_generate_designs") and not ref_key:
        meta["should_generate_designs"] = False
        meta["image_gen_error"] = "missing_room_photo"

    # Never leak underlying vendor model IDs or provider names to client UI
    public_meta = sanitize_public_metadata(meta)

    assistant_msg = Message(
        conversation_id=conversation_id,
        role="assistant",
        content=ai_result["content"],
        content_type=content_type,
        metadata_json=public_meta,
    )
    db.add(assistant_msg)
    conv.active_model_key = payload.model_profile_key
    if conv.title == "New Home Design Chat" and len(prior_rows) == 0:
        conv.title = payload.content[:48].strip()
    db.commit()
    db.refresh(assistant_msg)
    return assistant_msg


# --- Projects & Milestones ---
projects_router = APIRouter(prefix="/projects", tags=["Projects"])


@projects_router.post(
    "", response_model=ProjectResponse, status_code=status.HTTP_201_CREATED
)
def create_project(
    payload: ProjectCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Project:
    project = Project(
        user_id=current_user.id,
        name=payload.name,
        property_type=payload.property_type,
        location=payload.location or current_user.city,
        budget_target=payload.budget_target,
    )
    db.add(project)
    db.flush()
    default_milestones = [
        ("Planning & brief", "Room details & target budget", 0, True),
        ("Design concepts", "Review & finalize AI render", 1, False),
        ("Products & quotes", "Shortlist sellers & pro quotes", 2, False),
        ("Execution & handover", "On-site work & final styling", 3, False),
    ]
    for title, sub, order, done in default_milestones:
        db.add(
            ProjectMilestone(
                project_id=project.id,
                title=title,
                subtitle=sub,
                sort_order=order,
                is_completed=done,
            )
        )
    db.commit()
    db.refresh(project)
    return project


@projects_router.get("", response_model=list[ProjectResponse])
def list_projects(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[Project]:
    return list(
        db.scalars(
            select(Project)
            .where(Project.user_id == current_user.id)
            .order_by(Project.updated_at.desc())
        ).all()
    )


@projects_router.get("/{project_id}", response_model=ProjectResponse)
def get_project(
    project_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Project:
    project = db.get(Project, project_id)
    if not project or project.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    return project


@projects_router.get("/{project_id}/details", response_model=dict[str, Any])
def get_project_details(
    project_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    project = db.get(Project, project_id)
    if not project or project.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    milestones = list(
        db.scalars(
            select(ProjectMilestone)
            .where(ProjectMilestone.project_id == project_id)
            .order_by(ProjectMilestone.sort_order.asc())
        ).all()
    )
    quotes = list(
        db.scalars(
            select(Quotation)
            .where(Quotation.project_id == project_id)
            .order_by(Quotation.created_at.desc())
        ).all()
    )
    designs = list(
        db.scalars(select(Design).where(Design.project_id == project_id)).all()
    )
    return {
        "project": ProjectResponse.model_validate(project),
        "milestones": [MilestoneResponse.model_validate(m) for m in milestones],
        "quotations": [QuotationResponse.model_validate(q) for q in quotes],
        "designs": [_serialize_design(d) for d in designs],
    }


@projects_router.patch("/{project_id}", response_model=ProjectResponse)
def update_project(
    project_id: uuid.UUID,
    payload: ProjectUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Project:
    project = db.get(Project, project_id)
    if not project or project.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(project, field, value)
    db.commit()
    db.refresh(project)
    return project


@projects_router.post(
    "/{project_id}/milestones",
    response_model=MilestoneResponse,
    status_code=status.HTTP_201_CREATED,
)
def add_milestone(
    project_id: uuid.UUID,
    payload: MilestoneCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ProjectMilestone:
    project = db.get(Project, project_id)
    if not project or project.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    m = ProjectMilestone(project_id=project_id, **payload.model_dump())
    db.add(m)
    db.commit()
    db.refresh(m)
    return m


@projects_router.patch(
    "/{project_id}/milestones/{milestone_id}", response_model=MilestoneResponse
)
def update_milestone(
    project_id: uuid.UUID,
    milestone_id: uuid.UUID,
    payload: MilestoneUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ProjectMilestone:
    project = db.get(Project, project_id)
    if not project or project.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    m = db.get(ProjectMilestone, milestone_id)
    if not m or m.project_id != project_id:
        raise HTTPException(status_code=404, detail="Milestone not found.")
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(m, field, value)
    db.commit()
    db.refresh(m)
    return m


# --- Quotations ---
quotations_router = APIRouter(prefix="/quotations", tags=["Quotations"])


@quotations_router.get("", response_model=list[dict[str, Any]])
def list_quotations(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = list(
        db.scalars(
            select(Quotation)
            .where(Quotation.user_id == current_user.id)
            .order_by(Quotation.created_at.desc())
        ).all()
    )
    return [_serialize_quotation(q, db) for q in rows]


@quotations_router.get("/compare", response_model=dict[str, Any])
def compare_quotations(
    project_id: uuid.UUID = Query(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    proj = db.get(Project, project_id)
    if not proj or proj.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    rows = list(
        db.scalars(
            select(Quotation)
            .where(Quotation.project_id == project_id, Quotation.user_id == current_user.id)
            .order_by(Quotation.estimated_amount.asc())
        ).all()
    )
    items = []
    for q in rows:
        data = _serialize_quotation(q, db)
        verified = False
        if q.professional_id:
            pro = db.get(Professional, q.professional_id)
            verified = bool(pro and pro.is_verified)
        elif q.seller_id:
            sel = db.get(Seller, q.seller_id)
            verified = bool(sel and sel.is_verified)
        data["is_verified"] = verified
        items.append(data)
    lowest_id = items[0]["id"] if items else None
    spread = (
        round(items[-1]["estimated_amount"] - items[0]["estimated_amount"], 2)
        if len(items) >= 2
        else 0.0
    )
    return {
        "project_id": str(project_id),
        "project_name": proj.name,
        "count": len(items),
        "lowest_quote_id": lowest_id,
        "spread_amount": spread,
        "quotes": items,
    }


@quotations_router.post(
    "", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def create_quotation(
    payload: QuotationCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    proj = db.get(Project, payload.project_id)
    if not proj or proj.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Project not found.")
    if payload.professional_id and not db.get(Professional, payload.professional_id):
        raise HTTPException(status_code=404, detail="Professional not found.")
    if payload.seller_id and not db.get(Seller, payload.seller_id):
        raise HTTPException(status_code=404, detail="Seller not found.")
    q = Quotation(
        project_id=payload.project_id,
        user_id=current_user.id,
        professional_id=payload.professional_id,
        seller_id=payload.seller_id,
        scope=payload.scope.strip(),
        estimated_amount=payload.estimated_amount,
        status="requested",
    )
    db.add(q)
    db.commit()
    db.refresh(q)
    return _serialize_quotation(q, db)


# --- Orders (Authoritative DB pricing — never trusts client price!) ---
orders_router = APIRouter(prefix="/orders", tags=["Orders"])


@orders_router.get("", response_model=list[dict[str, Any]])
def list_orders(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = list(
        db.scalars(
            select(Order)
            .options(joinedload(Order.items))
            .where(Order.user_id == current_user.id)
            .order_by(Order.created_at.desc())
        )
        .unique()
        .all()
    )
    return [_serialize_order(o, db) for o in rows]


@orders_router.post(
    "", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def create_order(
    payload: OrderCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if payload.project_id:
        proj = db.get(Project, payload.project_id)
        if not proj or proj.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Project not found.")

    total = Decimal("0.00")
    order_items: list[OrderItem] = []
    max_warranty = 12
    for item in payload.items:
        product = db.get(Product, item.product_id)
        if not product or not product.is_active:
            raise HTTPException(
                status_code=404, detail=f"Product {item.product_id} is unavailable."
            )
        if product.warranty_months and product.warranty_months > max_warranty:
            max_warranty = product.warranty_months
        unit_price = Decimal(str(product.price))
        total += unit_price * item.quantity
        order_items.append(
            OrderItem(
                product_id=product.id,
                seller_id=product.seller_id,
                quantity=item.quantity,
                unit_price=unit_price,
            )
        )

    order = Order(
        user_id=current_user.id,
        project_id=payload.project_id,
        status="pending_confirmation",
        escrow_status="pending_payment",
        warranty_months=max_warranty,
        total_amount=total,
        currency="INR",
        items=order_items,
    )
    db.add(order)
    db.commit()
    db.refresh(order)
    return _serialize_order(order, db)


@orders_router.get("/{order_id}", response_model=dict[str, Any])
def get_order(
    order_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    order = db.scalar(
        select(Order)
        .options(joinedload(Order.items))
        .where(Order.id == order_id)
    )
    if not order or order.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Order not found.")
    return _serialize_order(order, db)


@orders_router.post("/{order_id}/qc-video", response_model=dict[str, Any])
def submit_order_qc_proof(
    order_id: uuid.UUID,
    payload: OrderQcProofRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Attach pre-dispatch QC proof & move escrow to 70% released / 30% held."""
    order = db.scalar(
        select(Order)
        .options(joinedload(Order.items))
        .where(Order.id == order_id)
    )
    if not order:
        raise HTTPException(status_code=404, detail="Order not found.")
    is_owner = order.user_id == current_user.id
    is_seller_owner = False
    if not is_owner:
        seller_ids = {item.seller_id for item in order.items}
        if seller_ids:
            owned_seller = db.scalar(
                select(Seller.id).where(
                    Seller.id.in_(seller_ids),
                    Seller.owner_user_id == current_user.id,
                )
            )
            is_seller_owner = owned_seller is not None
    if not (is_owner or is_seller_owner):
        raise HTTPException(status_code=404, detail="Order not found.")

    if payload.qc_media_key:
        try:
            storage_service.resolve_path(payload.qc_media_key)
        except (ValueError, FileNotFoundError) as exc:
            raise HTTPException(
                status_code=400, detail="Uploaded QC media file not found."
            ) from exc
        order.qc_media_key = payload.qc_media_key

    order.qc_notes = payload.qc_notes.strip()
    order.escrow_status = "qc_approved_70_released"
    if order.status == "pending_confirmation":
        order.status = "qc_verified_dispatched"
    db.commit()
    db.refresh(order)
    return _serialize_order(order, db)


@orders_router.post("/{order_id}/snag", response_model=dict[str, Any])
def report_order_snag(
    order_id: uuid.UUID,
    payload: OrderSnagReportRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Buyer reports delivery snag -> freezes final 30% seller payout."""
    order = db.scalar(
        select(Order)
        .options(joinedload(Order.items))
        .where(Order.id == order_id)
    )
    if not order or order.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Order not found.")

    if payload.snag_photo_key:
        try:
            storage_service.resolve_path(payload.snag_photo_key)
        except (ValueError, FileNotFoundError) as exc:
            raise HTTPException(
                status_code=400, detail="Uploaded snag photo not found."
            ) from exc
        order.snag_photo_key = payload.snag_photo_key

    order.snag_note = payload.snag_note.strip()
    order.escrow_status = "snag_frozen"
    order.status = "snag_reported"
    db.commit()
    db.refresh(order)
    return _serialize_order(order, db)


@orders_router.post("/{order_id}/confirm-delivery", response_model=dict[str, Any])
def confirm_order_delivery(
    order_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Buyer confirms good delivery -> releases final 30% payout & completes order."""
    order = db.scalar(
        select(Order)
        .options(joinedload(Order.items))
        .where(Order.id == order_id)
    )
    if not order or order.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Order not found.")
    order.escrow_status = "completed_released"
    order.status = "completed"
    db.commit()
    db.refresh(order)
    return _serialize_order(order, db)


# --- Trust Flows: Swatch Box & QR-Tracked Showroom Visits ---
trust_router = APIRouter(prefix="/trust", tags=["Trust & Swatches"])


@trust_router.post(
    "/swatch-bookings", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def create_swatch_booking(
    payload: SwatchBookingCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    product_id = payload.product_id
    seller_id = payload.seller_id

    if product_id:
        prod = db.get(Product, product_id)
        if not prod:
            raise HTTPException(status_code=404, detail="Product not found.")
        if not seller_id:
            seller_id = prod.seller_id

    if seller_id and not db.get(Seller, seller_id):
        raise HTTPException(status_code=404, detail="Seller not found.")

    booking = SwatchBooking(
        user_id=current_user.id,
        product_id=product_id,
        seller_id=seller_id,
        booking_type=payload.booking_type,
        fee_amount=Decimal("499.00"),
        refundable_credit=True,
        delivery_address=(
            payload.delivery_address.strip() if payload.delivery_address else None
        ),
        scheduled_date=(
            payload.scheduled_date.strip() if payload.scheduled_date else None
        ),
        qr_checkin_code=_generate_qr_checkin_code(db),
        status="requested",
        notes=payload.notes.strip() if payload.notes else None,
    )
    db.add(booking)
    db.commit()
    db.refresh(booking)
    return _serialize_swatch_booking(booking, db)


@trust_router.get("/swatch-bookings", response_model=list[dict[str, Any]])
def list_swatch_bookings(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = list(
        db.scalars(
            select(SwatchBooking)
            .where(SwatchBooking.user_id == current_user.id)
            .order_by(SwatchBooking.created_at.desc())
        ).all()
    )
    return [_serialize_swatch_booking(b, db) for b in rows]


@trust_router.post(
    "/swatch-bookings/{booking_id}/checkin", response_model=dict[str, Any]
)
def checkin_swatch_booking(
    booking_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    booking = db.get(SwatchBooking, booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Swatch booking not found.")
    is_owner = booking.user_id == current_user.id
    is_seller_owner = False
    if not is_owner and booking.seller_id:
        seller = db.get(Seller, booking.seller_id)
        is_seller_owner = bool(seller and seller.owner_user_id == current_user.id)
    if not (is_owner or is_seller_owner):
        raise HTTPException(status_code=404, detail="Swatch booking not found.")
    booking.status = "checked_in"
    db.commit()
    db.refresh(booking)
    return _serialize_swatch_booking(booking, db)


# --- Wishlist ---
wishlist_router = APIRouter(prefix="/wishlist", tags=["Wishlist"])


@wishlist_router.get("", response_model=list[dict[str, Any]])
def list_wishlist(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    product_ids = list(
        db.scalars(
            select(WishlistItem.product_id).where(
                WishlistItem.user_id == current_user.id
            )
        ).all()
    )
    if not product_ids:
        return []
    products = list(
        db.scalars(
            select(Product)
            .options(joinedload(Product.seller))
            .where(Product.id.in_(product_ids), Product.is_active.is_(True))
        ).all()
    )
    return [_serialize_product(p) for p in products]


@wishlist_router.post("/{product_id}", status_code=status.HTTP_201_CREATED)
def add_wishlist(
    product_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if not db.get(Product, product_id):
        raise HTTPException(status_code=404, detail="Product not found.")
    existing = db.scalar(
        select(WishlistItem).where(
            WishlistItem.user_id == current_user.id,
            WishlistItem.product_id == product_id,
        )
    )
    if not existing:
        db.add(WishlistItem(user_id=current_user.id, product_id=product_id))
        db.commit()
    return {"product_id": str(product_id), "wishlisted": True}


@wishlist_router.delete("/{product_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_wishlist(
    product_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    existing = db.scalar(
        select(WishlistItem).where(
            WishlistItem.user_id == current_user.id,
            WishlistItem.product_id == product_id,
        )
    )
    if existing:
        db.delete(existing)
        db.commit()


# --- Designs (Owner-isolated & anchored to original room photo!) ---
designs_router = APIRouter(prefix="/designs", tags=["Designs"])


def _get_owned_design(design_id: uuid.UUID, current_user: User, db: Session) -> Design:
    design = db.get(Design, design_id)
    if not design:
        raise HTTPException(status_code=404, detail="Design not found.")
    if design.user_id is not None and design.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="Not authorized to access this design.")
    if design.user_id is None and design.project_id is not None:
        proj = db.get(Project, design.project_id)
        if proj and proj.user_id != current_user.id:
            raise HTTPException(status_code=403, detail="Not authorized to access this design.")
    return design


@designs_router.get("", response_model=list[dict[str, Any]])
def list_designs(
    saved_only: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    user_proj_ids = list(
        db.scalars(select(Project.id).where(Project.user_id == current_user.id)).all()
    )
    stmt = select(Design).order_by(Design.created_at.desc())
    if user_proj_ids:
        stmt = stmt.where(
            (Design.user_id == current_user.id) | (Design.project_id.in_(user_proj_ids))
        )
    else:
        stmt = stmt.where(Design.user_id == current_user.id)
    if saved_only:
        stmt = stmt.where(Design.is_saved.is_(True))
    return [_serialize_design(d) for d in db.scalars(stmt).all()]


@designs_router.post(
    "/generate", response_model=list[dict[str, Any]], status_code=status.HTTP_201_CREATED
)
def generate_designs(
    payload: DesignGenerateRequestV2,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    if payload.project_id:
        proj = db.get(Project, payload.project_id)
        if not proj or proj.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Project not found.")

    if settings.ai_provider.strip().lower() == "bedrock":
        img_charge = calculate_image_charge()
        wallets = ensure_user_wallets(db, current_user)
        render_wallet = find_paid_wallet_for_render(
            wallets, payload.model_profile_key, int(img_charge["credits"]), allow_core_free=True
        )
        if render_wallet is None:
            raise HTTPException(
                status_code=status.HTTP_402_PAYMENT_REQUIRED,
                detail={
                    "error_code": "paid_plan_required",
                    "message": (
                        f"AI concept renders cost {img_charge['credits']} credits. "
                        "Recharge Core, Pro, or Max credits starting at ₹100."
                    ),
                },
            )
        img_charge["free_eligible"] = render_wallet.model_tier_key == "standard"
        try:
            render = image_generator.generate_interior_image(
                prompt=payload.prompt,
                style_hint=payload.style_hint,
                reference_storage_key=payload.reference_storage_key,
                control_strength=payload.control_strength,
                edit_mode=payload.edit_mode,
                search_prompt=payload.search_prompt,
                negative_prompt=payload.negative_prompt,
            )
            design = Design(
                user_id=current_user.id,
                project_id=payload.project_id,
                room_type=payload.room_type,
                title=f"{payload.room_type} Concept",
                style_tag=(payload.style_hint or ("Replace" if payload.edit_mode == "replace" else "Redesign"))[:40],
                short_description=payload.prompt[:200],
                image_storage_key=render["storage_key"],
                source_storage_key=payload.reference_storage_key,
                budget_min=0,
                budget_max=payload.budget_max or 0,
                is_ai_mock=False,
            )
            db.add(design)
            db.flush()
            db.add(
                DesignVersion(
                    design_id=design.id,
                    version_number=1,
                    modification_prompt=payload.prompt,
                    image_storage_key=render["storage_key"],
                    spec_json={"model_id": render["model_id"], "edit_mode": payload.edit_mode},
                )
            )
            charge_model_wallet(
                db,
                current_user,
                wallets,
                wallet_key=render_wallet.model_tier_key,
                tx_type="image_render",
                charge=img_charge,
                note=f"{payload.room_type} concept render",
                reference_id=str(design.id),
            )
            db.commit()
            db.refresh(design)
            return [_serialize_design(design)]
        except Exception as exc:
            raise HTTPException(
                status_code=502,
                detail=f"Bedrock image generation failed: {exc}",
            ) from exc

    raise HTTPException(
        status_code=503,
        detail="Set AI_PROVIDER=bedrock in .env to generate real AI interior images.",
    )


@designs_router.post("/stitch-room", response_model=dict[str, Any])
def stitch_room_views_endpoint(
    payload: dict[str, Any],
    current_user: User = Depends(get_current_user),
) -> dict[str, Any]:
    """Stitch 2..6 uploaded overlapping room photos with OpenCV (or Multi-View fallback)."""
    from app.services.room_collage import stitch_or_combine_room_views

    keys = payload.get("storage_keys")
    if not isinstance(keys, list) or len(keys) < 2:
        raise HTTPException(
            status_code=400, detail="Provide at least 2 uploaded storage_keys to stitch."
        )
    raw_list: list[bytes] = []
    for k in keys[:6]:
        try:
            raw_list.append(storage_service.read_bytes(str(k)))
        except (ValueError, FileNotFoundError) as exc:
            raise HTTPException(status_code=404, detail=f"Image not found: {k}") from exc

    img_bytes, mode, note = stitch_or_combine_room_views(raw_list)
    fname = "room_panorama.jpg" if mode == "panorama" else "room_multiview.jpg"
    out_key = storage_service.save_bytes(
        content=img_bytes, filename=fname, content_type="image/jpeg"
    )
    return {
        "storage_key": out_key,
        "url": storage_service.get_public_url(out_key),
        "mode": mode,
        "note": note,
    }


@designs_router.post(
    "/paint-preview", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def generate_paint_preview(
    payload: PaintPreviewRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Exact lighting-preserving `#RRGGBB` wall paint tint (zero AI shade drift)."""
    from app.services.paint_tint import apply_exact_wall_paint

    if payload.project_id:
        proj = db.get(Project, payload.project_id)
        if not proj or proj.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Project not found.")
    try:
        room_bytes = storage_service.read_bytes(payload.reference_storage_key)
        mask_bytes = storage_service.read_bytes(payload.mask_storage_key)
        tinted_bytes, _w, _h = apply_exact_wall_paint(
            room_bytes=room_bytes,
            mask_bytes=mask_bytes,
            hex_code=payload.hex_code,
            finish=payload.finish,
            strength=payload.strength,
        )
    except (ValueError, FileNotFoundError) as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    storage_key = storage_service.save_bytes(
        content=tinted_bytes, filename="wall_paint_preview.jpg", content_type="image/jpeg"
    )
    design = Design(
        user_id=current_user.id,
        project_id=payload.project_id,
        room_type="Wall Paint",
        title=f"{payload.title} ({payload.hex_code.upper()})",
        style_tag=f"{payload.finish.title()} Paint",
        short_description=f"Lighting-preserving {payload.finish} preview of {payload.hex_code.upper()}. Test a physical swatch in natural daylight before ordering.",
        image_storage_key=storage_key,
        source_storage_key=payload.reference_storage_key,
        budget_min=0,
        budget_max=0,
        is_ai_mock=False,
    )
    db.add(design)
    db.flush()
    db.add(
        DesignVersion(
            design_id=design.id,
            version_number=1,
            modification_prompt=f"Exact paint tint {payload.hex_code.upper()} ({payload.finish})",
            image_storage_key=storage_key,
            spec_json={"hex_code": payload.hex_code.upper(), "finish": payload.finish},
        )
    )
    db.commit()
    db.refresh(design)
    return _serialize_design(design)


@designs_router.post(
    "/edit-masked", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def edit_masked_design(
    payload: MaskedEditRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Erase clutter or inpaint ONLY the user-brushed mask region via Bedrock Stability."""
    if payload.project_id:
        proj = db.get(Project, payload.project_id)
        if not proj or proj.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Project not found.")
    img_charge = calculate_image_charge()
    wallets = ensure_user_wallets(db, current_user)
    render_wallet = find_paid_wallet_for_render(
        wallets, "standard", int(img_charge["credits"]), allow_core_free=True
    )
    if render_wallet is None:
        raise HTTPException(
            status_code=status.HTTP_402_PAYMENT_REQUIRED,
            detail={
                "error_code": "paid_plan_required",
                "message": (
                    f"AI masked edits cost {img_charge['credits']} credits. "
                    "Recharge Core, Pro, or Max credits starting at ₹100."
                ),
            },
        )
    img_charge["free_eligible"] = render_wallet.model_tier_key == "standard"
    try:
        render = image_generator.inpaint_masked_region(
            reference_storage_key=payload.reference_storage_key,
            mask_storage_key=payload.mask_storage_key,
            prompt=payload.prompt,
            negative_prompt=payload.negative_prompt,
            mode=payload.mode,
        )
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"Masked edit failed: {exc}") from exc

    design = Design(
        user_id=current_user.id,
        project_id=payload.project_id,
        room_type="Masked Edit",
        title="Erased Clutter" if payload.mode == "erase" else "Brush Edit Concept",
        style_tag="Erase" if payload.mode == "erase" else "Inpaint",
        short_description=(payload.prompt or "Erased selected region keeping untouched room identical.")[:200],
        image_storage_key=render["storage_key"],
        source_storage_key=payload.reference_storage_key,
        budget_min=0,
        budget_max=0,
        is_ai_mock=False,
    )
    db.add(design)
    db.flush()
    db.add(
        DesignVersion(
            design_id=design.id,
            version_number=1,
            modification_prompt=payload.prompt or payload.mode,
            image_storage_key=render["storage_key"],
            spec_json={"model_id": render["model_id"], "mode": payload.mode},
        )
    )
    charge_model_wallet(
        db,
        current_user,
        wallets,
        wallet_key=render_wallet.model_tier_key,
        tx_type="image_edit",
        charge=img_charge,
        note=f"Masked {payload.mode} edit",
        reference_id=str(design.id),
    )
    db.commit()
    db.refresh(design)
    return _serialize_design(design)


@designs_router.get("/{design_id}", response_model=dict[str, Any])
def get_design(
    design_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return _serialize_design(_get_owned_design(design_id, current_user, db))


@designs_router.patch("/{design_id}/save", response_model=dict[str, Any])
def toggle_save_design(
    design_id: uuid.UUID,
    payload: DesignSaveToggle,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    design = _get_owned_design(design_id, current_user, db)
    design.is_saved = payload.is_saved
    db.commit()
    db.refresh(design)
    return _serialize_design(design)


@designs_router.post("/{design_id}/modify", response_model=dict[str, Any])
def modify_design(
    design_id: uuid.UUID,
    payload: DesignModifyRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    design = _get_owned_design(design_id, current_user, db)
    existing_versions = list(
        db.scalars(select(DesignVersion).where(DesignVersion.design_id == design.id)).all()
    )
    next_ver = len(existing_versions) + 1
    # Anchor to original room photo by default to eliminate multi-turn diffusion drift
    ref_key = (
        design.source_storage_key
        if (payload.anchor_to_original and design.source_storage_key)
        else design.image_storage_key
    )
    new_key = design.image_storage_key
    if settings.ai_provider.strip().lower() == "bedrock" and not ref_key.startswith("samples/"):
        img_charge = calculate_image_charge()
        wallets = ensure_user_wallets(db, current_user)
        render_wallet = find_paid_wallet_for_render(
            wallets, payload.model_profile_key, int(img_charge["credits"]), allow_core_free=True
        )
        if render_wallet is None:
            raise HTTPException(
                status_code=status.HTTP_402_PAYMENT_REQUIRED,
                detail={
                    "error_code": "paid_plan_required",
                    "message": (
                        f"AI design edits cost {img_charge['credits']} credits. "
                        "Recharge Core, Pro, or Max credits starting at ₹100."
                    ),
                },
            )
        img_charge["free_eligible"] = render_wallet.model_tier_key == "standard"
        try:
            render = image_generator.generate_interior_image(
                prompt=payload.modification_prompt,
                style_hint="",
                reference_storage_key=ref_key,
                control_strength=payload.control_strength,
                edit_mode=payload.edit_mode,
                search_prompt=payload.search_prompt,
                negative_prompt=payload.negative_prompt,
            )
            new_key = render["storage_key"]
            design.image_storage_key = new_key
            design.is_ai_mock = False
            charge_model_wallet(
                db,
                current_user,
                wallets,
                wallet_key=render_wallet.model_tier_key,
                tx_type="image_edit",
                charge=img_charge,
                note=f"Modified design v{next_ver}",
                reference_id=str(design.id),
            )
        except Exception as exc:
            raise HTTPException(
                status_code=502, detail=f"Bedrock image modify failed: {exc}"
            ) from exc
    db.add(
        DesignVersion(
            design_id=design.id,
            version_number=next_ver,
            modification_prompt=payload.modification_prompt,
            image_storage_key=new_key,
            spec_json={"anchored_to_original": bool(payload.anchor_to_original and design.source_storage_key)},
        )
    )
    design.short_description = f"{payload.modification_prompt[:180]} (v{next_ver})"
    db.commit()
    db.refresh(design)
    return _serialize_design(design)


# --- Provider / Seller & Professional Onboarding ---
providers_router = APIRouter(prefix="/providers", tags=["Provider Onboarding"])


def _normalize_category(raw: str) -> str:
    cleaned = (raw or "").strip()
    aliases = {
        "furniture": "Furniture",
        "sofa": "Furniture",
        "carpet": "Carpets",
        "carpets": "Carpets",
        "rug": "Carpets",
        "rugs": "Carpets",
        "paint": "Paints",
        "paints": "Paints",
        "painting": "Paints",
        "lighting": "Lighting",
        "light": "Lighting",
        "decor": "Décor",
        "décor": "Décor",
        "material": "Materials",
        "materials": "Materials",
    }
    return aliases.get(cleaned.lower(), cleaned or "Furniture")


@providers_router.post(
    "/sellers", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def onboard_seller(
    payload: SellerCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    provider_type = _normalize_category(payload.provider_type)
    if provider_type not in ALLOWED_PROVIDER_TYPES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"provider_type must be one of: {', '.join(ALLOWED_PROVIDER_TYPES)}.",
        )
    phone = _normalize_phone(payload.phone)
    seller = Seller(
        owner_user_id=current_user.id,
        business_name=payload.business_name.strip(),
        provider_type=provider_type,
        city=payload.city.strip(),
        contact_email=payload.contact_email.lower().strip(),
        phone=phone,
        address=payload.address.strip() if payload.address else None,
        gst_number=payload.gst_number.strip().upper() if payload.gst_number else None,
        service_areas_json=[a.strip() for a in payload.service_areas if a.strip()],
        description=payload.description.strip() if payload.description else None,
        onboarding_status="pending_review",
        is_verified=False,
        rating=0.0,
    )
    db.add(seller)
    db.commit()
    db.refresh(seller)
    return _serialize_seller(seller)


@providers_router.get("/sellers/me", response_model=list[dict[str, Any]])
def list_my_sellers(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = list(
        db.scalars(
            select(Seller)
            .where(Seller.owner_user_id == current_user.id)
            .order_by(Seller.created_at.desc())
        ).all()
    )
    return [_serialize_seller(s) for s in rows]


@providers_router.patch("/sellers/{seller_id}", response_model=dict[str, Any])
def update_my_seller(
    seller_id: uuid.UUID,
    payload: SellerUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    seller = db.get(Seller, seller_id)
    if not seller or seller.owner_user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Seller profile not found.")
    updates = payload.model_dump(exclude_unset=True)
    if "provider_type" in updates and updates["provider_type"]:
        updates["provider_type"] = _normalize_category(updates["provider_type"])
    if "phone" in updates and updates["phone"]:
        updates["phone"] = _normalize_phone(updates["phone"])
    if "service_areas" in updates:
        updates["service_areas_json"] = updates.pop("service_areas")
    for field, value in updates.items():
        setattr(seller, field, value.strip() if isinstance(value, str) else value)
    db.commit()
    db.refresh(seller)
    return _serialize_seller(seller)


@providers_router.post(
    "/sellers/{seller_id}/products",
    response_model=dict[str, Any],
    status_code=status.HTTP_201_CREATED,
)
def create_seller_product(
    seller_id: uuid.UUID,
    payload: ProductCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    seller = db.get(Seller, seller_id)
    if not seller or seller.owner_user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Seller profile not found.")

    category = _normalize_category(payload.category)
    # Enforce category-specific dimension authenticity!
    if category == "Paints" and not payload.coverage_sqft:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Paint listings require coverage_sqft (sq.ft covered per pack/coat) so quantity math is accurate.",
        )
    if category in ("Furniture", "Carpets") and not (
        (payload.width_cm and payload.depth_cm) or payload.dimensions
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"{category} listings require width_cm & depth_cm (or dimensions) so Chaukath can validate room fit.",
        )
    if payload.image_storage_key:
        try:
            storage_service.resolve_path(payload.image_storage_key)
        except (ValueError, FileNotFoundError) as exc:
            raise HTTPException(
                status_code=400, detail="Uploaded product image not found."
            ) from exc

    dims_label = payload.dimensions
    if not dims_label and payload.width_cm and payload.depth_cm:
        dims_label = (
            f"{int(round(payload.width_cm))} × {int(round(payload.depth_cm))}"
            + (f" × {int(round(payload.height_cm))}" if payload.height_cm else "")
            + " cm"
        )
    elif not dims_label and payload.coverage_sqft:
        dims_label = f"Covers ~{int(round(payload.coverage_sqft))} sqft/coat"

    product = Product(
        seller_id=seller.id,
        name=payload.name.strip(),
        category=category,
        brand=payload.brand.strip() if payload.brand else None,
        sku=payload.sku.strip() if payload.sku else None,
        price=payload.price,
        currency="INR",
        unit_label=payload.unit_label.strip(),
        availability=payload.availability.strip(),
        delivery_estimate=payload.delivery_estimate.strip() if payload.delivery_estimate else None,
        description=payload.description.strip(),
        dimensions=dims_label,
        width_cm=payload.width_cm,
        depth_cm=payload.depth_cm,
        height_cm=payload.height_cm,
        coverage_sqft=payload.coverage_sqft,
        color_finish=payload.color_finish.strip() if payload.color_finish else None,
        hex_code=payload.hex_code.upper() if payload.hex_code else None,
        stock_qty=payload.stock_qty,
        warranty_months=payload.warranty_months,
        moq=payload.moq,
        material=payload.material.strip() if payload.material else None,
        specs_json=payload.specs_json or {},
        image_storage_key=payload.image_storage_key,
        requires_quote=payload.requires_quote,
        is_active=True,
    )
    db.add(product)
    db.commit()
    db.refresh(product)
    product.seller = seller
    return _serialize_product(product)


@providers_router.patch("/products/{product_id}", response_model=dict[str, Any])
def update_my_product(
    product_id: uuid.UUID,
    payload: ProductUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    product = db.scalar(
        select(Product).options(joinedload(Product.seller)).where(Product.id == product_id)
    )
    if not product or product.seller.owner_user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Product not found.")
    updates = payload.model_dump(exclude_unset=True)
    if "category" in updates and updates["category"]:
        updates["category"] = _normalize_category(updates["category"])
    for field, value in updates.items():
        setattr(product, field, value.strip() if isinstance(value, str) else value)
    db.commit()
    db.refresh(product)
    return _serialize_product(product)


@providers_router.post(
    "/professionals", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def onboard_professional(
    payload: ProfessionalCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    phone = _normalize_phone(payload.phone)
    pro = Professional(
        owner_user_id=current_user.id,
        full_name=payload.full_name.strip(),
        category=payload.category.strip(),
        specialization=payload.specialization.strip(),
        phone=phone,
        experience_years=payload.experience_years,
        service_location=payload.service_location.strip(),
        consultation_charge=payload.consultation_charge,
        charge_unit=payload.charge_unit.strip(),
        bio=payload.bio.strip() if payload.bio else None,
        rating=0.0,
        review_count=0,
        onboarding_status="pending_review",
        is_verified=False,
    )
    db.add(pro)
    db.commit()
    db.refresh(pro)
    return _serialize_pro(pro)


@providers_router.get("/professionals/me", response_model=list[dict[str, Any]])
def list_my_professionals(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = list(
        db.scalars(
            select(Professional)
            .where(Professional.owner_user_id == current_user.id)
            .order_by(Professional.created_at.desc())
        ).all()
    )
    return [_serialize_pro(p) for p in rows]


@providers_router.get(
    "/sellers/{seller_id}/products/csv-template",
    response_class=PlainTextResponse,
)
def get_product_csv_template(seller_id: uuid.UUID) -> PlainTextResponse:
    header = (
        "name,category,brand,sku,price,unit_label,description,"
        "width_cm,depth_cm,height_cm,coverage_sqft,hex_code,"
        "color_finish,material,stock_qty,warranty_months,moq,delivery_estimate\n"
    )
    sample_paint = (
        "Matte Warm White Emulsion,Paints,YourBrand,PNT-001,1850,4L bucket,"
        "Low-VOC matte interior wall paint,,,,120,#F3EFE6,Matte,Acrylic Emulsion,40,36,1,2-4 days\n"
    )
    sample_furn = (
        "Compact Solid Oak Desk,Furniture,YourBrand,FRN-001,11500,piece,"
        "Wall-hugging study desk,100,50,75,,,Natural Oak,Solid Oak,12,24,1,5-7 days\n"
    )
    return PlainTextResponse(
        content=header + sample_paint + sample_furn,
        media_type="text/csv",
        headers={"Content-Disposition": 'attachment; filename="chaukath_catalog_template.csv"'},
    )


def _opt_float(val: str | None) -> float | None:
    s = (val or "").strip()
    return float(s) if s else None


def _opt_int(val: str | None) -> int | None:
    s = (val or "").strip()
    return int(float(s)) if s else None


@providers_router.post(
    "/sellers/{seller_id}/products/import-csv",
    response_model=dict[str, Any],
    status_code=status.HTTP_201_CREATED,
)
async def import_seller_products_csv(
    seller_id: uuid.UUID,
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    seller = db.get(Seller, seller_id)
    if not seller or seller.owner_user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Seller profile not found.")
    raw = await file.read()
    if not raw or len(raw) > 5 * 1024 * 1024:
        raise HTTPException(
            status_code=400, detail="CSV file must be between 1 byte and 5 MB."
        )
    try:
        text = raw.decode("utf-8-sig")
    except UnicodeDecodeError as exc:
        raise HTTPException(
            status_code=400, detail="CSV file must be UTF-8 encoded."
        ) from exc

    reader = csv.DictReader(io.StringIO(text))
    if not reader.fieldnames:
        raise HTTPException(status_code=400, detail="CSV file has no header row.")

    created: list[Product] = []
    errors: list[dict[str, Any]] = []
    hex_re = re.compile(r"^#[0-9A-Fa-f]{6}$")

    for idx, row in enumerate(reader, start=2):
        # Skip fully blank rows
        if not any((v or "").strip() for v in row.values()):
            continue
        try:
            name = (row.get("name") or "").strip()
            category = _normalize_category(row.get("category") or seller.provider_type)
            description = (row.get("description") or "").strip()
            price_val = _opt_float(row.get("price"))
            if len(name) < 2:
                raise ValueError("name is required (min 2 chars)")
            if not price_val or price_val <= 0:
                raise ValueError("price must be > 0")
            if len(description) < 5:
                raise ValueError("description is required (min 5 chars)")
            if category not in ALLOWED_PROVIDER_TYPES:
                raise ValueError(f"unsupported category '{category}'")

            width_cm = _opt_float(row.get("width_cm"))
            depth_cm = _opt_float(row.get("depth_cm"))
            height_cm = _opt_float(row.get("height_cm"))
            coverage_sqft = _opt_float(row.get("coverage_sqft"))
            hex_code = (row.get("hex_code") or "").strip().upper() or None
            if hex_code and not hex_re.match(hex_code):
                raise ValueError(f"invalid hex_code '{hex_code}' (expected #RRGGBB)")
            if category == "Paints" and (not coverage_sqft or coverage_sqft <= 0):
                raise ValueError("Paints rows require coverage_sqft > 0")
            if category in ("Furniture", "Carpets") and not (width_cm and depth_cm):
                raise ValueError(f"{category} rows require width_cm and depth_cm")

            stock_qty = _opt_int(row.get("stock_qty"))
            warranty_months = _opt_int(row.get("warranty_months"))
            moq = _opt_int(row.get("moq")) or 1
            if stock_qty is not None and stock_qty < 0:
                raise ValueError("stock_qty cannot be negative")
            if warranty_months is not None and warranty_months < 0:
                raise ValueError("warranty_months cannot be negative")
            if moq < 1:
                raise ValueError("moq must be >= 1")

            dims_label = None
            if width_cm and depth_cm:
                dims_label = (
                    f"{int(round(width_cm))} × {int(round(depth_cm))}"
                    + (f" × {int(round(height_cm))}" if height_cm else "")
                    + " cm"
                )
            elif coverage_sqft:
                dims_label = f"Covers ~{int(round(coverage_sqft))} sqft/coat"

            prod = Product(
                seller_id=seller.id,
                name=name,
                category=category,
                brand=(row.get("brand") or "").strip() or None,
                sku=(row.get("sku") or "").strip() or None,
                price=price_val,
                currency="INR",
                unit_label=(row.get("unit_label") or "").strip() or "piece",
                availability="In Stock" if (stock_qty is None or stock_qty > 0) else "Out of Stock",
                delivery_estimate=(row.get("delivery_estimate") or "").strip() or "3–7 days",
                description=description,
                dimensions=dims_label,
                width_cm=width_cm,
                depth_cm=depth_cm,
                height_cm=height_cm,
                coverage_sqft=coverage_sqft,
                color_finish=(row.get("color_finish") or "").strip() or None,
                hex_code=hex_code,
                stock_qty=stock_qty,
                warranty_months=warranty_months,
                moq=moq,
                material=(row.get("material") or "").strip() or None,
                is_active=True,
            )
            db.add(prod)
            created.append(prod)
        except Exception as exc:
            errors.append({"row": idx, "reason": str(exc)})

    if created:
        db.commit()
        for prod in created:
            db.refresh(prod)
            prod.seller = seller

    return {
        "created_count": len(created),
        "skipped_count": len(errors),
        "errors": errors,
        "products": [_serialize_product(p) for p in created],
    }


@providers_router.get("/categories", response_model=list[str])
def list_provider_categories() -> list[str]:
    return list(ALLOWED_PROVIDER_TYPES)


# --- Marketplace (public active catalog from real PostgreSQL) ---
marketplace_router = APIRouter(tags=["Marketplace"])


@marketplace_router.get("/products", response_model=list[dict[str, Any]])
def list_products(
    category: str | None = Query(default=None),
    q: str | None = Query(default=None),
    city: str | None = Query(default=None),
    max_width_cm: float | None = Query(default=None),
    seller_id: uuid.UUID | None = Query(default=None),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    stmt = (
        select(Product)
        .options(joinedload(Product.seller))
        .where(Product.is_active.is_(True))
        .order_by(Product.created_at.desc())
    )
    if category and category != "All":
        stmt = stmt.where(Product.category == _normalize_category(category))
    if seller_id:
        stmt = stmt.where(Product.seller_id == seller_id)
    if q:
        pattern = f"%{q.strip()}%"
        stmt = stmt.where(
            Product.name.ilike(pattern)
            | Product.description.ilike(pattern)
            | Product.brand.ilike(pattern)
        )
    products = list(db.scalars(stmt).all())
    if city and city.strip() and city.strip().lower() != "all":
        needle = city.strip().lower()
        products = [
            p
            for p in products
            if needle in (p.seller.city or "").lower()
            or any(needle in str(a).lower() for a in (p.seller.service_areas_json or []))
        ]
    if max_width_cm is not None:
        products = [
            p for p in products if p.width_cm is None or p.width_cm <= max_width_cm
        ]
    return [_serialize_product(p) for p in products]


@marketplace_router.get("/products/{product_id}", response_model=dict[str, Any])
def get_product(product_id: uuid.UUID, db: Session = Depends(get_db)) -> dict[str, Any]:
    product = db.scalar(
        select(Product)
        .options(joinedload(Product.seller))
        .where(Product.id == product_id)
    )
    if not product:
        raise HTTPException(status_code=404, detail="Product not found.")
    return _serialize_product(product)


@marketplace_router.get("/professionals", response_model=list[dict[str, Any]])
def list_professionals(
    category: str | None = Query(default=None),
    city: str | None = Query(default=None),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    stmt = select(Professional).order_by(Professional.rating.desc(), Professional.created_at.desc())
    if category and category != "All":
        stmt = stmt.where(Professional.category == category)
    rows = list(db.scalars(stmt).all())
    if city and city.strip() and city.strip().lower() != "all":
        needle = city.strip().lower()
        rows = [p for p in rows if needle in (p.service_location or "").lower()]
    return [_serialize_pro(p) for p in rows]


# --- Admin Provider Verification Gate (disabled 503 unless ADMIN_API_KEY is set) ---
admin_router = APIRouter(prefix="/admin", tags=["Admin Verification"])


def _require_admin_key(x_admin_key: str | None = Header(default=None)) -> None:
    expected = (settings.admin_api_key or "").strip()
    if not expected:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Admin verification API is disabled until ADMIN_API_KEY is configured in .env.",
        )
    if not x_admin_key or not secrets.compare_digest(x_admin_key.strip(), expected):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN, detail="Invalid admin key."
        )


@admin_router.get("/pending-providers", response_model=dict[str, Any])
def list_pending_providers(
    _: None = Depends(_require_admin_key),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    sellers = list(
        db.scalars(
            select(Seller).where(Seller.onboarding_status == "pending_review")
        ).all()
    )
    pros = list(
        db.scalars(
            select(Professional).where(Professional.onboarding_status == "pending_review")
        ).all()
    )
    return {
        "sellers": [_serialize_seller(s) for s in sellers],
        "professionals": [_serialize_pro(p) for p in pros],
    }


@admin_router.post("/sellers/{seller_id}/review", response_model=dict[str, Any])
def review_seller(
    seller_id: uuid.UUID,
    payload: AdminReviewRequest,
    _: None = Depends(_require_admin_key),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    seller = db.get(Seller, seller_id)
    if not seller:
        raise HTTPException(status_code=404, detail="Seller not found.")
    approved = payload.action == "approve"
    seller.onboarding_status = "verified" if approved else "rejected"
    seller.is_verified = approved
    db.commit()
    db.refresh(seller)
    return _serialize_seller(seller)


@admin_router.post("/professionals/{pro_id}/review", response_model=dict[str, Any])
def review_professional(
    pro_id: uuid.UUID,
    payload: AdminReviewRequest,
    _: None = Depends(_require_admin_key),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    pro = db.get(Professional, pro_id)
    if not pro:
        raise HTTPException(status_code=404, detail="Professional not found.")
    approved = payload.action == "approve"
    pro.onboarding_status = "verified" if approved else "rejected"
    pro.is_verified = approved
    db.commit()
    db.refresh(pro)
    return _serialize_pro(pro)


# --- Plugins & Backend Model Profiles ---
plugins_router = APIRouter(prefix="/plugins", tags=["Plugins & Models"])


@plugins_router.get("", response_model=list[PluginResponse])
def list_plugins(db: Session = Depends(get_db)) -> list[Plugin]:
    return list(db.scalars(select(Plugin).order_by(Plugin.name.asc())).all())


@plugins_router.post("/enable")
def enable_plugin(
    payload: PluginToggleRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if payload.conversation_id:
        conv = db.get(Conversation, payload.conversation_id)
        if not conv or conv.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Conversation not found.")
        current = set(conv.enabled_plugins_json or [])
        current.add(payload.plugin_key)
        conv.enabled_plugins_json = sorted(current)
        db.commit()
    return {"plugin_key": payload.plugin_key, "enabled": True}


@plugins_router.post("/disable")
def disable_plugin(
    payload: PluginToggleRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if payload.conversation_id:
        conv = db.get(Conversation, payload.conversation_id)
        if not conv or conv.user_id != current_user.id:
            raise HTTPException(status_code=404, detail="Conversation not found.")
        current = set(conv.enabled_plugins_json or [])
        current.discard(payload.plugin_key)
        conv.enabled_plugins_json = sorted(current)
        db.commit()
    return {"plugin_key": payload.plugin_key, "enabled": False}


@api_router.get(
    "/models", response_model=list[ModelProfileResponse], tags=["Plugins & Models"]
)
def list_model_profiles() -> list[ModelProfileResponse]:
    """Return non-vendor Chaukath capability taxonomy (Essential / Studio / Signature)."""
    return [ModelProfileResponse(**entry) for entry in list_public_model_profiles()]


# --- Billing, Credits & Subscriptions (₹100/100 credits, 20% markup on backend cost) ---
billing_router = APIRouter(prefix="/billing", tags=["Billing & Credits"])


@billing_router.get("/summary", response_model=dict[str, Any])
def get_billing_summary(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    wallets = grant_signup_bonus_if_missing(db, current_user)
    db.commit()
    db.refresh(current_user)
    return serialize_billing_summary(current_user, wallets)


@billing_router.get("/plans", response_model=dict[str, Any])
def get_billing_plans() -> dict[str, Any]:
    return {
        "payment_mode": (settings.payment_mode or "pilot").strip().lower(),
        "currency": "INR",
        "inr_per_credit": float(settings.inr_per_credit),
        "free_starter_credits": int(settings.free_starter_credits),
        "models": list_public_model_profiles(),
        "plans": list_public_plans(),
        "plans_by_model": list_public_plans_by_model(),
    }


@billing_router.get("/ledger", response_model=list[dict[str, Any]])
def get_credit_ledger(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[dict[str, Any]]:
    rows = list(
        db.scalars(
            select(CreditTransaction)
            .where(CreditTransaction.user_id == current_user.id)
            .order_by(CreditTransaction.created_at.desc())
            .limit(40)
        ).all()
    )
    out = []
    for r in rows:
        tier_label = (
            "Visual Render"
            if r.model_profile_key == "image_render"
            else (
                get_taxonomy_entry(r.model_profile_key)["name"]
                if r.model_profile_key
                else None
            )
        )
        out.append(
            {
                "id": str(r.id),
                "tx_type": r.tx_type,
                "assistant_tier_name": tier_label,
                "credits_delta": int(r.credits_delta),
                "free_delta": int(r.free_delta),
                "paid_delta": int(r.paid_delta),
                "charged_inr": float(r.charged_inr),
                "note": r.note,
                "created_at": r.created_at.isoformat(),
            }
        )
    return out


@billing_router.post(
    "/subscribe", response_model=dict[str, Any], status_code=status.HTTP_201_CREATED
)
def subscribe_plan(
    payload: SubscribeRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    plan_info = resolve_plan_or_custom(
        payload.model_tier_key, payload.plan_key, payload.custom_amount_inr
    )
    sub, _tx, wallets = activate_subscription(db, current_user, plan_info)
    db.commit()
    db.refresh(current_user)
    tier_name = get_taxonomy_entry(sub.model_tier_key)["name"]
    return {
        "subscription": {
            "id": str(sub.id),
            "model_tier_key": sub.model_tier_key,
            "model_name": tier_name,
            "plan_key": sub.plan_key,
            "plan_name": sub.plan_name,
            "amount_inr": float(sub.amount_inr),
            "credits_granted": int(sub.credits_granted),
            "status": sub.status,
            "payment_mode": sub.payment_mode,
        },
        "summary": serialize_billing_summary(current_user, wallets),
        "message": (
            f"Added {sub.credits_granted} {tier_name} credits ({sub.plan_name}) in pilot mode. "
            "Online payments connect once Razorpay / Cashfree KYC goes live."
        ),
    }


@billing_router.get("/margin-report", response_model=dict[str, Any])
def get_admin_margin_report(
    _: None = Depends(_require_admin_key),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """Admin-only reconciliation showing actual backend cost vs. user charges & markup %."""
    rows = list(
        db.scalars(
            select(CreditTransaction).where(
                CreditTransaction.tx_type.in_(["ai_chat", "image_render", "image_edit"])
            )
        ).all()
    )
    subs = list(db.scalars(select(Subscription)).all())
    total_cost = sum(float(r.bedrock_cost_inr) for r in rows)
    total_usage_charged = sum(float(r.charged_inr) for r in rows)
    total_sub_rev = sum(float(s.amount_inr) for s in subs)
    total_sub_budget = sum(float(s.estimated_bedrock_budget_inr) for s in subs)
    achieved_markup = (
        round(((total_usage_charged - total_cost) / total_cost) * 100, 2)
        if total_cost > 0
        else 0.0
    )
    return {
        "target_markup_multiplier": float(settings.bedrock_markup_multiplier),
        "target_markup_percent": round((float(settings.bedrock_markup_multiplier) - 1.0) * 100, 2),
        "metered_calls": len(rows),
        "total_backend_cost_inr": round(total_cost, 2),
        "total_usage_charged_inr": round(total_usage_charged, 2),
        "achieved_markup_percent": achieved_markup,
        "subscription_revenue_inr": round(total_sub_rev, 2),
        "subscription_backend_budget_inr": round(total_sub_budget, 2),
        "subscription_expected_margin_inr": round(total_sub_rev - total_sub_budget, 2),
    }


@api_router.get("/health", tags=["Health"])
def health_check() -> dict[str, Any]:
    bedrock_ready = bool(
        settings.ai_provider.lower() == "bedrock"
        and settings.standard_model_id.strip()
        and settings.aws_region.strip()
    )
    return {
        "status": "ok",
        "service": settings.app_name,
        "env": settings.app_env,
        "ai_provider": settings.ai_provider,
        "bedrock_configured": bedrock_ready,
    }


api_router.include_router(auth_router)
api_router.include_router(addresses_router)
api_router.include_router(uploads_router)
api_router.include_router(conversations_router)
api_router.include_router(projects_router)
api_router.include_router(quotations_router)
api_router.include_router(orders_router)
api_router.include_router(trust_router)
api_router.include_router(wishlist_router)
api_router.include_router(designs_router)
api_router.include_router(providers_router)
api_router.include_router(marketplace_router)
api_router.include_router(admin_router)
api_router.include_router(billing_router)
api_router.include_router(plugins_router)
