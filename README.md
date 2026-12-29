# Chaukath — From Inspiration to Reality.

AI-powered conversational home design & multi-seller home improvement marketplace for India (INR `₹`).

## Repository Structure

```text
chaukath/
├── frontend/               # Flutter (Material 3, Riverpod, GoRouter, Dio)
│   ├── assets/images/      # 13 bespoke warm interior, product & avatar images
│   └── lib/
│       ├── core/           # Theme, color tokens, INR formatter, config, Dio client
│       ├── shared/         # Domain models, ChaukathLogoMark, 4-tab shell
│       ├── data/           # Contracts, mock fixtures & FastAPI repo stubs
│       ├── providers/      # Riverpod controllers (chat, plugins, cart, projects, quotes)
│       ├── routing/        # GoRouter config
│       └── features/       # Onboarding, Chat (Home), Designs, Explore, Professionals, Projects, Account
├── backend/                # Modular FastAPI + SQLAlchemy 2.0 + Alembic + JWT
│   ├── alembic/            # Migration runner bound to all 19 normalized UUID tables
│   ├── app/                # api/v1 routers, models, schemas, services, core
│   └── Dockerfile
├── docker-compose.yml      # Development (Postgres 16 + FastAPI hot reload)
├── docker-compose.prod.yml # Production template
└── .env.example
```

## Design Direction

- **Primary Home:** AI-first conversational planner (`Home`, `Explore`, `Projects`, `Account` 4-tab nav).
- **Palette:** Warm Ivory `#FAF7F2`, Sand `#F1EAE1`, White `#FFFFFF`, Deep Forest Green `#2E4D36` (primary CTA), Terracotta Wood `#85532F` (secondary accent), Sage `#6D8063`, Success `#527A50`.
- **Expandable Composer:** Compact by default with on-demand toolbar for Image Upload (camera/gallery/sample empty room), Plugins, Tools, and logical Model Profiles (`Standard` / `Advanced` / `Creative`).

## Running the Flutter App (Phase 1 Mock Mode)

```powershell
cd frontend
flutter pub get
flutter run --dart-define=USE_MOCK_DATA=true
```

To point at your local FastAPI backend later (Phase 2+):

```powershell
flutter run --dart-define=USE_MOCK_DATA=false --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```

> **Note:** On `2026-12-19`, Flutter/Dart and Docker were not installed on the build machine, so `flutter analyze`/`flutter run` and `docker compose up` should be run after installing the respective SDKs.

## Running Backend & PostgreSQL (Docker Compose)

```powershell
cp .env.example .env
docker compose up --build
```

Run database migrations inside the backend container:

```powershell
docker compose exec backend alembic revision --autogenerate -m "initial_schema"
docker compose exec backend alembic upgrade head
```

Interactive OpenAPI documentation is available at:
- Swagger UI: `http://localhost:8000/docs`
- ReDoc: `http://localhost:8000/redoc`
- Health check: `http://localhost:8000/api/v1/health`

## Key API Endpoints

- **Auth:** `POST /api/v1/auth/register`, `POST /api/v1/auth/login`, `POST /api/v1/auth/refresh`
- **Conversations:** `POST /api/v1/conversations`, `GET /api/v1/conversations`, `GET /api/v1/conversations/{id}`, `POST /api/v1/conversations/{id}/messages`
- **Projects:** `POST /api/v1/projects`, `GET /api/v1/projects`, `GET /api/v1/projects/{id}`, `PATCH /api/v1/projects/{id}`
- **Designs:** `POST /api/v1/designs/generate`, `GET /api/v1/designs/{id}`, `POST /api/v1/designs/{id}/modify`
- **Marketplace:** `GET /api/v1/products`, `GET /api/v1/products/{id}`, `GET /api/v1/professionals`
- **Plugins & Models:** `GET /api/v1/plugins`, `POST /api/v1/plugins/enable`, `POST /api/v1/plugins/disable`, `GET /api/v1/models`

## Phased Roadmap

1. **Phase 1 (Complete):** Polished Flutter UI, bespoke local imagery, full conversational mock flow, expandable composer, Design Details, Explore/Marketplace, Professionals, Projects & Account.
2. **Phase 2 (Scaffolded):** FastAPI modular backend, 19 normalized UUID PostgreSQL models, Alembic, JWT auth, Docker Compose, object-storage abstraction.
3. **Phase 3 (Next):** Live AI orchestrator (replacing `MockAIOrchestrator`), image understanding, real design generation, SSE/WebSocket streaming.
4. **Phase 4 (Planned):** Seller/professional onboarding, live quotations, orders, and INR payment gateway (UPI/cards).
