import { bindings, defineConfig } from "cf/config";

// Cloudflare Worker configuration for RoboVolunteers 6-digit Email OTP + Invite Gate.
// Select the test environment with `--mode test`.
// Note: `keep_vars` is not supported in `cf`; store dashboard-managed runtime values
// like `ADMIN_EMAILS` as Worker secrets (`cf workers secrets update ADMIN_EMAILS --worker <name>`)
// so they are preserved across `cf deploy`.
export default defineConfig((ctx) => {
	switch (ctx.mode) {
		case "test": {
			return {
				worker: {
					name: "robovolunteers-auth-otp-test",
					compatibilityDate: "2026-10-31",
					entrypoint: "src/index.ts",
					env: {
						PUBLIC_APP_URL: bindings.text("https://test.robovolunteers.link"),
						SENDER_EMAIL: bindings.text("noreply@roboref.app"),
						SENDER_NAME: bindings.text("RoboVolunteers (Test)"),
						MAX_DAILY_EMAILS_PER_USER: bindings.text("12"),
						MAX_HOURLY_EMAILS_PER_IP: bindings.text("20"),
						MAX_MINUTE_EMAILS_PER_IP: bindings.text("5"),
						MAX_DAILY_EMAILS_GLOBAL: bindings.text("150"),
						OTP_COOLDOWN_SECONDS: bindings.text("60"),
						OTP_TTL_SECONDS: bindings.text("600"),
						MAX_OTP_ATTEMPTS: bindings.text("5"),
						REQUIRE_TURNSTILE: bindings.text("false"),
						ALLOWED_ORIGINS: bindings.text("https://test.robovolunteers.link,https://*.robovolunteers.link,https://robovolunteers-test.james-pearson.workers.dev,https://*.james-pearson.workers.dev,https://robovolunteers-test.web.app,https://robovolunteers-test.firebaseapp.com,http://localhost:5000,http://localhost:8080"),
						AUTH_OTP_KV: bindings.kv({
							id: "7674cbbe2e604aabb49f33001a4f7956",
						}),
						EMAIL: bindings.sendEmail({}),
					},
				},
			};
		}
		default: {
			return {
				worker: {
					name: "roboref-volunteer-auth-otp",
					compatibilityDate: "2026-10-31",
					entrypoint: "src/index.ts",
					env: {
						PUBLIC_APP_URL: bindings.text("https://robovolunteers.link"),
						SENDER_EMAIL: bindings.text("noreply@roboref.app"),
						SENDER_NAME: bindings.text("RoboVolunteers"),
						MAX_DAILY_EMAILS_PER_USER: bindings.text("12"),
						MAX_HOURLY_EMAILS_PER_IP: bindings.text("20"),
						MAX_MINUTE_EMAILS_PER_IP: bindings.text("5"),
						MAX_DAILY_EMAILS_GLOBAL: bindings.text("150"),
						OTP_COOLDOWN_SECONDS: bindings.text("60"),
						OTP_TTL_SECONDS: bindings.text("600"),
						MAX_OTP_ATTEMPTS: bindings.text("5"),
						REQUIRE_TURNSTILE: bindings.text("false"),
						ALLOWED_ORIGINS: bindings.text("https://robovolunteers.link,https://*.robovolunteers.link,https://volunteer.roboref.app,https://roboref.app,https://*.roboref.app,https://roboref-volunteer-hub.james-pearson.workers.dev,https://*.james-pearson.workers.dev,https://volunteer-wrangler.web.app,https://volunteer-wrangler.firebaseapp.com,http://localhost:5000,http://localhost:8080"),
						AUTH_OTP_KV: bindings.kv({
							id: "56a7095032b24708883e172169b4ae27",
						}),
						EMAIL: bindings.sendEmail({}),
					},
				},
			};
		}
	}
});
