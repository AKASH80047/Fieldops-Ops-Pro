# FieldOps Pro SaaS Web

Responsive browser build of the FieldOps Pro Flutter application.

## Build

The hosting configuration serves `dist/`. Generate it before starting the
preview or deploying:

```bash
cd saas-web
./build.sh
```

## Local preview

```bash
cd saas-web
python3 -m http.server 4173 --directory dist
```

Then open `http://localhost:4173`. Do not open `dist/index.html` directly with
`file://`; Flutter web assets require an HTTP server.

Mock builds support shareable role previews for browser QA:

- `http://localhost:4173/?demoRole=customer`
- `http://localhost:4173/?demoRole=technician`
- `http://localhost:4173/?demoRole=admin`

These shortcuts are ignored when `USE_MOCKS=false`.

Workspace tabs can also be deep-linked with `tab`, for example
`/#/customer?tab=bookings`, `/#/tech?tab=earnings`, and
`/#/admin?tab=reports`.

The application starts in demo mode by default. To connect a deployed API,
pass build-time configuration through the script:

```bash
./build.sh --dart-define=USE_MOCKS=false \
  --dart-define=API_BASE_URL=https://api.example.com/api/v1
```

## API contracts reused

- `POST /auth/login`
- `GET /admin/dashboard`
- `GET /admin/jobs`
- `GET /services`
- `GET /invoices`
- `GET /notifications`

No backend business rules are duplicated. Demo data is presentation-only and is automatically replaced when an authenticated API connection succeeds.
