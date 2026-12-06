# RoboVolunteers Privacy Policy

**Last Updated:** December 2026

RoboVolunteers ("we", "our", or "the app") is an unofficial volunteer management and event coordination application designed for volunteers and tournament staff at VEX Robotics competitions (initially focused on the United Kingdom). We believe your personal contact information should stay protected, and we design our software with minimal data collection and strict access isolation.

---

### 1. Invite-Only Authentication & Session Storage
* **Authentication Methods:** Access to RoboVolunteers is restricted to invited volunteers. You may sign in using **Continue with Google** or a passwordless **6-digit Email OTP** sent via our Cloudflare Worker (`workers/auth-otp`) and Cloudflare Email Service.
* **Invite Validation:** When joining as a new volunteer, your one-time invitation code is validated server-side against Cloudflare Workers KV and linked to your verified Firebase Authentication account (`inviteVerified` claim).
* **Persistent Sessions:** Your sign-in session is managed by **Firebase Authentication** (`Persistence.LOCAL` on Web, Keychain on iOS, Keystore on Android) so you remain signed in on your device until you explicitly log out.

---

### 2. Data Stored in Cloud Firestore
RoboVolunteers uses **Google Cloud Firestore** (London `europe-west2` region) with strict security rules (`firestore.rules`) that separate public roster data from private contact details:

* **Roster-Visible Volunteer Profile (`volunteers/{uid}`):**  
  Stores your display name, declared volunteer qualifications, preferred roles, optional certifications note, and an anonymized forwarding alias identifier. This information is visible only to authenticated, invite-verified volunteers.
* **Private Contact Details (`volunteer_private/{uid}`):**  
  Your verified email address and optional phone number are stored in a strictly owner-only document. Collection listing is disabled, and other volunteers cannot read your private email address or phone number from rosters.
* **Event Signups (`event_signups/{sku}_{uid}`):**  
  When you mark yourself as Available or Confirmed for an event, your display name, signup status, offered roles, and optional event notes are stored so other verified volunteers on that event roster can coordinate staffing.

---

### 3. Local Device Storage & Permissions
* **Local Preferences:** Theme selection (Device, Light, Dark) is stored locally on your device using `SharedPreferences`.
* **No Advertising or Tracking:** RoboVolunteers contains zero third-party advertising SDKs, ad trackers, telemetry beacons, or commercial data brokers.
* **No Sensitive Device Permissions:** RoboVolunteers does **not** request access to your camera, photo library, microphone, precise location, contacts, or SMS. Standard network access is used for authentication, event listings, and roster coordination.

---

### 4. Third-Party Services & Public APIs
* **VEX Events API Proxy:** To display upcoming VEX Robotics competitions, RoboVolunteers fetches public event listings from `events.vex.com` via our RoboAppsServer proxy (`robovolunteers.link/api/*` / `test.robovolunteers.link/api/*`). These requests fetch public tournament metadata and do not transmit your personal volunteer profile or contact details.
* **Infrastructure Providers:** Authentication, rate limiting, web hosting, and database storage run on Cloudflare Workers / KV / Email Service and Google Firebase / Cloud Firestore using HTTPS encryption in transit and encryption at rest.

---

### 5. Data Retention & Deletion (UK GDPR)
* **Managing Your Data:** You can edit your display name, optional phone number, qualifications, and role preferences at any time from your **Profile** screen, or withdraw your signup from any event roster.
* **Right to Erasure:** You can request deletion of your account and associated Firestore profile/private documents at any time by contacting the developer. Firestore security rules also permit verified account owners to delete their own `volunteers`, `volunteer_private`, and `event_signups` documents.
* **One-Time Invite & OTP Records:** Short-lived email verification codes expire automatically in Cloudflare KV (typically within 10 minutes), and rate-limit counters expire automatically.

---

### 6. Children’s Privacy
RoboVolunteers is an operational coordination tool intended for adult competition volunteers, Head Referees, Judge Advisors, and Event Partners (intended for users aged 13 and older). We do not knowingly collect or solicit personal information from children under the age of 13.

---

### 7. Trademark Disclaimer
RoboVolunteers is an independent, unofficial tool and is not affiliated with, sponsored by, or endorsed by VEX Robotics, Inc. or the Global Robotics & Science Foundation. VEX is a registered trademark of Innovation First International, Inc.

---

### 8. Contact & Inquiries
If you have questions, concerns, or data deletion requests regarding this Privacy Policy or your data, please contact the developer via email at:

[dev@robovolunteers.link](mailto:dev@robovolunteers.link)

Or open an issue on GitHub:

[https://github.com/FrogletApps/RoboVolunteers/issues](https://github.com/FrogletApps/RoboVolunteers/issues)
