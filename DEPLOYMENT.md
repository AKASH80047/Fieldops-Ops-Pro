# FieldOps Pro — Production Deployment Checklist & Cost Guide

> **Status:** Preparation complete. No domain or paid hosting plan has been purchased yet.

---

## 1. Verified Monthly & Annual Costs (Before Spending Money)

| Service | Plan | Verified Price | What It Covers |
|---|---|---|---|
| **Domain (`fieldopspro.in`)** | Namecheap `.in` *(Cloudflare Registrar does not support `.in`)* | **~\$11.98 / year** (~\₹1,100–\₹1,120/yr) | Custom domain + WHOIS privacy |
| **Flutter Web** | Firebase Hosting (`fieldops-pro-1cf37`) — Spark Plan | **\$0 / month** (free tier: 10 GB storage, 10 GB/mo transfer) | Global CDN, free SSL, SPA routing, `/.well-known/` files |
| **Backend API** | Render — Starter Web Service (Hobby Workspace \$0/mo) | **\$7 / month** | Always-on Node.js + Express + TS (0.5 vCPU, 512 MB RAM), TLS, logs |
| **Database** | Render — Managed PostgreSQL Basic-256MB | **~\$6–\$7 / month** | Persistent SSD (1 GB included, \$0.30/GB extra), PITR backups |
| **Total Recurring** | | **~\$13–\$14 / month** + **~\$12 / year** domain | Always-on HTTPS production stack |

*(Optional later: Google Play Console \$25 one-time, Apple Developer \$99/year.)*

---

## 2. Prepared Configuration Files in This Repo

- **Render Blueprint:** `render.yaml` (Backend + Managed PostgreSQL in Singapore region, `/health` check, `prisma migrate deploy`)
- **Backend Production Env Template:** `backend/.env.production.example`
- **Backend Proxy Support:** `backend/src/app.ts` (`trust proxy` enabled for Render rate limiting)
- **Firebase Hosting:** `firebase.json` (SPA rewrites for `/customer`, `/tech`, `/admin`, `/login`, `/signup`, plus JSON headers for `/.well-known/*`)
- **App Links / Universal Links & Fallback:**
  - `web/.well-known/assetlinks.json`
  - `web/.well-known/apple-app-site-association`
  - `web/download/index.html`
  - `android/app/src/main/AndroidManifest.xml` (`autoVerify="true"` for `app.fieldopspro.in` and `fieldopspro.in`)
  - `ios/Runner/Runner.entitlements` + `ios/Runner/Info.plist` (`FlutterDeepLinkingEnabled = true`)
- **GitHub Actions:**
  - `.github/workflows/deploy-web.yml` (runs `flutter test`, builds web with `https://api.fieldopspro.in/api/v1`, deploys to Firebase Hosting)
  - `.github/workflows/backend-ci.yml` (runs `npm ci`, `prisma generate`, `tsc`, `vitest`, optional Render deploy hook)

---

## 3. Step-by-Step Go-Live Sequence (After Your Approval)

1. **Purchase `fieldopspro.in`** on Namecheap (or your preferred registrar supporting `.in`).
2. **Deploy Backend & PostgreSQL on Render:**
   - Connect `https://github.com/AKASH80047/Fieldops-Ops-Pro.git` in Render → **New Blueprint** → selects `render.yaml`.
   - Fill `sync: false` secrets in Render Dashboard (`FIREBASE_SERVICE_ACCOUNT_JSON`, `GOOGLE_MAPS_SERVER_KEY`, payment/storage keys).
   - Add custom domain `api.fieldopspro.in` in Render and point a `CNAME` record (`api` → `<your-service>.onrender.com`) in your DNS.
3. **Add Custom Domain in Firebase Hosting:**
   - In Firebase Console (`fieldops-pro-1cf37`) → Hosting → **Add custom domain** for `app.fieldopspro.in` (and optionally `fieldopspro.in`).
   - Add the verification `TXT` and `A` records shown by Firebase to your DNS; Firebase provisions SSL automatically.
4. **Configure GitHub Secrets (for Auto-Deployment):**
   - `FIREBASE_SERVICE_ACCOUNT_FIELDOPS_PRO_1CF37`: JSON key from Firebase Console / `firebase init hosting:github`.
   - `RENDER_DEPLOY_HOOK_URL` *(optional)*: from Render Service → Settings → Deploy Hook.
5. **Finalize Mobile App Links (When Publishing Native Apps):**
   - Update `applicationId` / `PRODUCT_BUNDLE_IDENTIFIER` from `com.example.*` to your production ID.
   - Replace `REPLACE_WITH_PRODUCTION_RELEASE_SHA256_FINGERPRINT` in `web/.well-known/assetlinks.json`.
   - Replace `REPLACE_WITH_APPLE_TEAM_ID` in `web/.well-known/apple-app-site-association` and link `Runner.entitlements` in Xcode.
   - Update Play Store / App Store links in `web/download/index.html`.
6. **External Verification:**
   - `curl https://api.fieldopspro.in/health` → `{"status":"ok"}`
   - Open `https://app.fieldopspro.in/customer`, `https://app.fieldopspro.in/tech`, `https://app.fieldopspro.in/admin`, and `https://app.fieldopspro.in/download` in an external browser & mobile device.
   - Verify `https://app.fieldopspro.in/.well-known/assetlinks.json` and `/.well-known/apple-app-site-association` return `200 OK` with `application/json`.
