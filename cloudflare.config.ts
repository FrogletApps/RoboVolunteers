import { bindings, defineConfig } from "cf/config";

// Cloudflare Workers Static Assets configuration for RoboVolunteers (Flutter Web SPA).
// Static requests + SPA fallback are served directly from Cloudflare's edge with free unlimited bandwidth.
// Select the test environment with `--mode test`.
export default defineConfig((ctx) => {
	switch (ctx.mode) {
		case "test": {
			return {
				worker: {
					name: "robovolunteers-test",
					compatibilityDate: "2026-10-31",
					entrypoint: "workers/web/index.ts",
					workersDev: true,
					previewUrls: true,
					assets: {
						notFoundHandling: "single-page-application",
						runWorkerFirst: [
							"/privacy",
							"/privacy/",
						],
					},
					domains: [
						"test.robovolunteers.link",
					],
					env: {
						ASSETS: bindings.assets(),
					},
				},
			};
		}
		default: {
			return {
				worker: {
					name: "roboref-volunteer-hub",
					compatibilityDate: "2026-10-31",
					entrypoint: "workers/web/index.ts",
					workersDev: true,
					previewUrls: true,
					assets: {
						notFoundHandling: "single-page-application",
						runWorkerFirst: [
							"/privacy",
							"/privacy/",
						],
					},
					domains: [
						"robovolunteers.link",
					],
					env: {
						ASSETS: bindings.assets(),
					},
				},
			};
		}
	}
});
