# FieldOps Pro

> **Live App:** https://fieldops-pro-1cf37.web.app

## Live App URLs

- **Web App:** https://fieldops-pro-1cf37.web.app
- **Customer:** https://fieldops-pro-1cf37.web.app/customer
- **Technician:** https://fieldops-pro-1cf37.web.app/tech
- **Admin:** https://fieldops-pro-1cf37.web.app/admin
- **App Download Fallback:** https://fieldops-pro-1cf37.web.app/download/

Premium, responsive Flutter foundation for an AI-assisted field-service SaaS. It ships with functional mock flows for Customer, Technician, and Manager roles, so it can be demonstrated before a backend exists.

## Run

```bash
flutter pub get
flutter run
```

For the responsive Flutter web app:

```bash
flutter run -d chrome
flutter build web --release
```

Deploy the generated `build/web/` directory to any static host. Configure the
host to fall back to `index.html` for app routes, and pass the production API
with `--dart-define=API_BASE_URL=https://api.example.com/api/v1` when building.

Select a role on sign-in to enter its dedicated, permission-scoped workspace. Demo credentials are prefilled; any valid email and a six-character password work.

## Architecture

Features follow `data`, `domain`, and `presentation` boundaries. Presentation uses `flutter_bloc` events/states and Equatable; dependencies are registered through GetIt. `MockAuthRepository` is deliberately replaceable by a Dio-backed repository. `ApiClient` reads `API_BASE_URL` from `--dart-define`, centralizes headers/errors, and provides the refresh-token interception seam.

```
lib/
  app/                 application, DI, GoRouter routes
  core/                tokens, reusable components, networking
  features/
    auth/ booking/ jobs/ tracking/ invoice/ profile/
    customer/ technician/ admin/
```

## Backend integration

Provide `--dart-define=API_BASE_URL=https://api.example.com`; replace mock repositories with endpoint implementations such as `/auth/login`, `/bookings`, `/jobs`, `/tracking`, and `/invoices`. Secure token persistence and offline sync can be attached at the repository boundary without changing screen code.

The Node/PostgreSQL service now lives in `backend/`. Flutter keeps `USE_MOCKS=true` by default only in debug/profile builds; release builds default to the real API. To use real authentication against a running local API:

```bash
flutter run --dart-define=USE_MOCKS=false \
  --dart-define=API_BASE_URL=http://10.0.2.2:4000/api/v1
```

See `backend/README.md` for database migration, security, Swagger, testing, and deployment instructions. Do not disable mock mode until PostgreSQL migrations and required seed users have been created.

## Hosted web output

The responsive Flutter application can also be generated directly into the
hosting directory used by `saas-web/.openai/hosting.json`:

```bash
cd saas-web
./build.sh
python3 -m http.server 4173 --directory dist
```

Open `http://localhost:4173`. Configure the deployed dashboard origin in
`CORS_ORIGINS` before enabling a remote API.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
