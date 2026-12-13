# RoboVolunteers — Auth OTP Cloudflare Worker

Standalone Cloudflare Worker (`workers/auth-otp/`) providing:
- **Admin Portal & One-Time Invite Codes** backed by Cloudflare KV (`AUTH_OTP_KV`):
  - Manually configured administrators (`ADMIN_EMAILS` dashboard variable/secret and/or Firebase Auth `admin: true` custom claim) can generate single-use invite codes (`RV-XXXX-XXXX-XXXX`) with ready-to-share hyperlinks (`https://robovolunteers.link/?invite=...`), optional recipient notes, batch creation, expiry, and revocation.
  - `GET /api/auth/me`: Cryptographically verifies the caller's Firebase ID Token and reports `inviteVerified` and `isAdmin`.
  - `GET /api/admin/invites`, `POST /api/admin/invites`, `POST /api/admin/invites/:id/revoke` (`DELETE /api/admin/invites/:id`): Admin-only endpoints for managing one-time volunteer invite codes.
- **Server-side Invite Code Validation** against one-time KV invite codes (strictly single-use across both Email OTP and Google Sign-In) with optional fallback to static `INVITE_CODES` secret (constant-time comparison).
- **6-Digit Passwordless Email OTP** delivered natively via **Cloudflare Email Service** (`send_email` binding).
- **4-Layer Rate Limiting & Quota Protection** backed by Cloudflare KV (`AUTH_OTP_KV`):
  - **Per-User Cooldown**: Max 1 OTP per 60 seconds (`OTP_COOLDOWN_SECONDS = 60`).
  - **Per-User Daily Cap**: Max **12 emails per 24 hours** per email (`MAX_DAILY_EMAILS_PER_USER = 12`).
  - **Per-IP Cap**: Max 5 requests/minute and 20 requests/hour (`CF-Connecting-IP`).
  - **Global Daily Circuit Breaker**: Hard cap of 150 emails/day (`MAX_DAILY_EMAILS_GLOBAL = 150`).
  - **Pre-Send Gatekeeping**: Cloudflare Turnstile + invite code check (for new users) or Firebase Auth account check (for returning users) *before* `env.EMAIL.send()` is ever called.
- **Firebase Custom Token Minting & Google Invite Claiming**:
  - `POST /api/auth/request-otp` + `POST /api/auth/verify-otp`: Issues `RS256` custom tokens with `{ inviteVerified: true }` and sets persistent Firebase Auth custom claims so device sessions stay logged in indefinitely across restarts.
  - `POST /api/auth/claim-invite`: Cryptographically verifies a caller's Firebase ID Token (RS256 against Google's public JWKS) and invitation code for first-time **Continue with Google** users before stamping `{ inviteVerified: true }` (sends 0 emails).

## Production Deployment Steps

1. **Onboard Sending Domain in Cloudflare**:
   - In Cloudflare Dashboard -> **Compute** -> **Email Service** -> **Email Sending**, onboard `roboref.app` so SPF/DKIM/DMARC records are active.

2. **Create Cloudflare KV Namespace**:
   ```bash
   cd workers/auth-otp
   npx cf kv namespaces create --title AUTH_OTP_KV
   ```
   Paste the returned namespace `id` into the default `AUTH_OTP_KV` binding in `cloudflare.config.ts`.

3. **Configure Worker Secrets & Admin Emails**:
   ```bash
   npx cf workers secrets update INVITE_CODES --worker roboref-volunteer-auth-otp                 # Optional static/bootstrap codes (can be left empty once using one-time codes)
   npx cf workers secrets update OTP_HMAC_SECRET --worker roboref-volunteer-auth-otp
   npx cf workers secrets update FIREBASE_SERVICE_ACCOUNT_JSON --worker roboref-volunteer-auth-otp
   npx cf workers secrets update TURNSTILE_SECRET_KEY --worker roboref-volunteer-auth-otp
   ```

   **Setting up Admins Manually (`ADMIN_EMAILS`)**:
   - Store `ADMIN_EMAILS` as a **Worker Secret** (comma-separated list of verified admin email addresses, e.g. `admin1@example.com,admin2@example.com`) via `npx cf workers secrets update ADMIN_EMAILS --worker roboref-volunteer-auth-otp` or in the Cloudflare Dashboard → **Workers & Pages** → `roboref-volunteer-auth-otp` → **Settings** → **Variables and Secrets** (Type: **Secret**).
   - Because `cf` does not support Wrangler's `keep_vars`, storing `ADMIN_EMAILS` as a **Secret** (rather than an unmanaged plaintext variable) ensures it is preserved across `cf deploy` and stays private to your Cloudflare account (never committed to Git).
   - You can also set Firebase Auth custom claim `{"admin": true}` via the Firebase Admin SDK. Adding or removing an email from `ADMIN_EMAILS` takes effect immediately.

4. **Deploy**:
   ```bash
   npm install
   npm test
   npx cf deploy
   ```

## Test Environment Deployment (`robovolunteers-auth-otp-test`)

1. **Create a separate Test KV Namespace**:
   ```bash
   cd workers/auth-otp
   npx cf kv namespaces create --title AUTH_OTP_KV_TEST
   ```
   Paste the returned namespace `id` into the `case "test"` `AUTH_OTP_KV` binding in `cloudflare.config.ts`.

2. **Configure Test Worker Secrets & Admin Emails** (using the `RoboVolunteers-Test` Firebase service account):
   ```bash
   npx cf workers secrets update INVITE_CODES --worker robovolunteers-auth-otp-test
   npx cf workers secrets update OTP_HMAC_SECRET --worker robovolunteers-auth-otp-test
   npx cf workers secrets update FIREBASE_SERVICE_ACCOUNT_JSON --worker robovolunteers-auth-otp-test
   npx cf workers secrets update TURNSTILE_SECRET_KEY --worker robovolunteers-auth-otp-test
   npx cf workers secrets update ADMIN_EMAILS --worker robovolunteers-auth-otp-test
   ```

3. **Deploy Test Worker**:
   ```bash
   npm run deploy:test
   ```
