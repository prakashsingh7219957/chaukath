"""Environment-driven application configuration.

ONLY AWS Bedrock (bedrock-runtime) is used for AI inference and image
generation. No S3, Cognito, RDS, or other AWS services are used.
"""

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    app_name: str = "Chaukath API"
    app_env: str = "development"
    api_v1_prefix: str = "/api/v1"
    debug: bool = True

    # PostgreSQL (local Docker container)
    database_url: str = (
        "postgresql+psycopg://chaukath:chaukath_dev@localhost:5432/chaukath_db"
    )

    # JWT Security
    jwt_secret_key: str = "change-me-in-production-use-long-random-secret"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 14

    # CORS
    cors_origins: str = "http://localhost:3000,http://localhost:8080,http://127.0.0.1:8080"

    # Local disk storage ONLY (no S3)
    storage_backend: str = "local"
    local_storage_dir: str = "./uploads"
    max_upload_size_mb: int = 10

    # Phone + OTP Auth ("dev" returns dev_otp for testing; switch to "sms" once an SMS gateway is wired)
    otp_mode: str = "dev"
    otp_expire_minutes: int = 5
    otp_max_attempts: int = 5

    # Optional invite code to protect AWS Bedrock credits when sharing publicly.
    invite_code: str = ""

    # Admin verification gate (empty = disabled with HTTP 503 so no weak default exists).
    admin_api_key: str = ""

    # --- Credits, Subscription & 20% Markup Billing (backend-only!) ---
    # Every new user gets 500 free credits usable on the starter ("standard") tier.
    # Paid packs start at ₹100 for 100 credits (₹1.00 / credit).
    # Markup multiplier 1.20 means ₹2,000 Bedrock cost -> ₹2,400 charged to user.
    free_starter_credits: int = 500
    inr_per_credit: float = 1.0
    bedrock_markup_multiplier: float = 1.20
    usd_to_inr: float = 85.0
    payment_mode: str = "pilot"  # "pilot" (no real card charge) | "live" (requires PG webhook)

    # AI Provider: "mock" | "bedrock"
    ai_provider: str = "mock"

    # AWS Bedrock-only settings (backend-only; NEVER exposed to Flutter)
    aws_region: str = "us-east-2"
    aws_access_key_id: str | None = None
    aws_secret_access_key: str | None = None
    aws_session_token: str | None = None

    # Logical profile -> Bedrock text/vision model ID (backend-only; NEVER exposed to Flutter)
    # `standard` (Core) -> Qwen3, `pro` (Pro) -> Claude Sonnet, `apex` (Max) -> Claude Opus
    standard_model_id: str = ""
    advanced_model_id: str = ""
    creative_model_id: str = ""
    pro_model_id: str = "us.anthropic.claude-sonnet-4-6"
    apex_model_id: str = "us.anthropic.claude-opus-4-6-v1"

    # Estimated Bedrock USD / 1K token rates (override in .env for exact AWS bill reconciliation)
    standard_input_usd_per_1k: float = 0.00015
    standard_output_usd_per_1k: float = 0.00060
    pro_input_usd_per_1k: float = 0.00300      # Sonnet ~$3 / 1M in
    pro_output_usd_per_1k: float = 0.01500     # Sonnet ~$15 / 1M out
    apex_input_usd_per_1k: float = 0.00500     # Opus ~$5 / 1M in
    apex_output_usd_per_1k: float = 0.02500    # Opus ~$25 / 1M out
    image_gen_usd_per_render: float = 0.08     # ~$0.08 * 85 * 1.20 = ₹8.16 -> 9 credits

    # Image Generation Provider: "bedrock" (Stability) | "gemini" (instruction-based photo editing)
    image_gen_provider: str = "bedrock"

    # Google Gemini Image Edit (backend-only; NEVER exposed to Flutter)
    gemini_api_key: str = ""
    gemini_image_model_id: str = "gemini-2.5-flash-image"
    gemini_image_usd_per_render: float = 0.034  # ~$0.034 * 85 * 1.20 = ₹3.47 -> 4 credits

    # AWS Bedrock Image Generation (ACTIVE cross-region profile in us-east-2)
    image_gen_region: str = "us-east-2"
    image_gen_model_id: str = "us.stability.stable-image-control-structure-v1:0"
    image_edit_model_id: str = "us.stability.stable-style-transfer-v1:0"


settings = Settings()
