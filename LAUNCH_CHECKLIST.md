# FieldOps Pro launch checklist

## Required before client/public release

- Replace Android `com.example.field_ops_pro` and iOS `com.example.fieldOpsPro` with the final organization-owned identifiers, then register the new apps in Firebase.
- Configure a private Android upload/release keystore and Apple signing/team. Never ship the current debug-signed Android bundle.
- Build with `USE_MOCKS=false` and the real HTTPS `API_BASE_URL`.
- Deploy PostgreSQL and the Node API with strong JWT/Aadhaar secrets and production CORS origins.
- Configure protected object storage and signer credentials for eKYC and job photos.
- Reauthenticate Firebase CLI/Admin, enable server credentials, deploy Firestore rules, and enable push/sync where required.
- Configure a payment provider and webhook verification. Online payment create/verify is currently not implemented.
- Configure transactional email/SMS and finish registration, resend verification, forgot-password, and reset-password flows.
- Add real Terms of Service, Privacy Policy, support contact, data-retention/deletion policy, and Play/App Store privacy declarations.
- Run staging end-to-end tests on physical Android and iOS devices using production-like services before store submission.

## Verified in this workspace

- Flutter static analysis passes.
- Flutter automated tests pass, including customer/admin/technician responsive flows and required job-photo evidence.
- Backend TypeScript build and API tests pass.
- Production npm dependency audit reports zero known vulnerabilities.
- Android release App Bundle compiles successfully.
- Firebase mobile initialization succeeds for project `fieldops-pro-1cf37`.
