import { defineWranglerConfig } from "wrangler/experimental-config";

export default defineWranglerConfig((ctx) => {
	switch (ctx.mode) {
		case "test": {
			return {
				assetsDirectory: "./app/build/web",
			};
		}
		default: {
			return {
				assetsDirectory: "./app/build/web",
			};
		}
	}
});
