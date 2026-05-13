# Copilot instructions for `ssmcs_app`

## Build, test, and lint

### Flutter app
- Fetch packages: `flutter pub get`
- Analyze: `flutter analyze`
- Run all tests: `flutter test`
- Run one file: `flutter test test/features/sales/pos_screen_test.dart`
- Run one named test: `flutter test test/data/sync_service_test.dart --name "test_ack_conflict_moves_to_conflict_queue"`

### Python backend
- Install dependencies: `python -m pip install -r requirements.txt`
- Run all tests: `python -m pytest`
- Run one file: `python -m pytest tests/test_auth.py`
- Run one test: `python -m pytest tests/test_auth.py -k token`

## High-level architecture

- This repo is a hybrid Flutter + FastAPI system for small-shop management and compliance.
- The Flutter app lives under `lib/` and starts in `lib/main.dart`, where a SQLite database is opened and injected through Riverpod.
- `lib/core/router.dart` owns app navigation and the role-based shell; the active tabs change by authenticated role.
- Feature state is mostly Riverpod `NotifierProvider`/`FutureProvider` code under `lib/features/**`; shared UI widgets live in `lib/shared/`.
- `lib/core/shop_repository.dart` defines the shared domain models used by the app (`ShopItem`, `DashboardSnapshot`, `ReportSnapshot`, `CartLine`, etc.) plus the repository contract.
- `lib/data/local_db.dart` and `lib/data/sync_service.dart` implement the offline sync pipeline: pending sales, synced sales, conflict queue, dead-letter queue, and KRA outbox handling.
- The Python backend is a FastAPI app rooted at `app/main.py`.
- `dependencies.py` wires singleton repositories/services, request context, and idempotency cache for the backend.
- Domain logic is split by capability in `auth_api/`, `sales_api/`, `inventory_api/`, `credit_api/`, `analytics_api/`, and `subscription_api/`.
- Backend middleware in `app/middleware/` handles JWT auth, tenant propagation, and role checks before routes execute.
- `db/outbox_worker.py` processes the sales outbox and submits KRA/eTIMS invoices asynchronously.

## Key conventions

- Keep Flutter code feature-first: screen widgets in `lib/features/<feature>/`, provider/state code alongside the screen, and reusable visuals in `lib/shared/`.
- Use Riverpod for dependency injection and shared state; widgets should read providers instead of constructing services or databases directly.
- Preserve the role-based navigation contract in `lib/core/router.dart` when adding screens or tabs.
- For backend endpoints, follow the existing FastAPI pattern: `router.py` for routes, `schemas.py` for Pydantic models, `service.py` for business logic, and `models.py` for repositories/data objects.
- Backend routes expect authenticated user context plus shop/tenant headers; preserve the JWT + tenant middleware flow when adding new endpoints.
- Sales creation is idempotent and tied to an `Idempotency-Key` header; keep that behavior intact for any sale-related changes.
- Sync/outbox code distinguishes accepted, duplicate, conflict, and rejected records; route new error handling into the same dead-letter/conflict paths instead of inventing new ones.
