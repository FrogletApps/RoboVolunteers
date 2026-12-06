import { describe, it } from "node:test";
import assert from "node:assert";
import { createWebWorker } from "./index.ts";

describe("RoboVolunteers Web Worker (/privacy & Static Assets)", () => {
  it("serves responsive HTML from Cloudflare ASSETS binding and escapes unsafe HTML", async () => {
    const worker = createWebWorker();
    const mockMarkdown =
      '# RoboVolunteers Privacy Policy\n\n- Uses `SharedPreferences` & <script>alert("xss")</script>\n';

    const res = await worker.fetch(
      new Request("https://robovolunteers.link/privacy"),
      {
        ASSETS: {
          fetch: async (input: RequestInfo | URL) => {
            const reqUrl =
              typeof input === "string"
                ? input
                : input instanceof URL
                  ? input.toString()
                  : input.url;
            assert.match(reqUrl, /\/assets\/assets\/privacy\.md$/);
            return new Response(mockMarkdown, { status: 200 });
          },
        },
      }
    );

    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/html/);
    const html = await res.text();
    assert.match(html, /<title>RoboVolunteers Privacy Policy<\/title>/);
    assert.match(html, /<h1>RoboVolunteers Privacy Policy<\/h1>/);
    assert.match(html, /<code>SharedPreferences<\/code>/);
    assert.match(html, /&lt;script&gt;alert\(&quot;xss&quot;\)&lt;\/script&gt;/);
    assert.doesNotMatch(html, /<script>alert/);
  });

  it("serves raw markdown when requested via Accept header", async () => {
    const worker = createWebWorker();
    const mockMarkdown = "# RoboVolunteers Privacy Policy\n\nRaw content";

    const res = await worker.fetch(
      new Request("https://robovolunteers.link/privacy/", {
        headers: { Accept: "text/markdown" },
      }),
      {
        ASSETS: {
          fetch: async () => new Response(mockMarkdown, { status: 200 }),
        },
      }
    );

    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/markdown/);
    assert.strictEqual(await res.text(), mockMarkdown);
  });

  it("returns 503 when ASSETS fails to load privacy.md", async () => {
    const worker = createWebWorker();
    const originalError = console.error;
    console.error = () => {};

    try {
      const res = await worker.fetch(
        new Request("https://robovolunteers.link/privacy"),
        {
          ASSETS: {
            fetch: async () => {
              throw new Error("ASSETS unavailable");
            },
          },
        }
      );

      assert.strictEqual(res.status, 503);
      assert.strictEqual(
        await res.text(),
        "Privacy policy is temporarily unavailable."
      );
    } finally {
      console.error = originalError;
    }
  });

  it("delegates non-privacy routes to ASSETS", async () => {
    const worker = createWebWorker();
    let forwardedUrl = "";

    const res = await worker.fetch(
      new Request("https://robovolunteers.link/manifest.json"),
      {
        ASSETS: {
          fetch: async (input: RequestInfo | URL) => {
            forwardedUrl =
              typeof input === "string"
                ? input
                : input instanceof URL
                  ? input.toString()
                  : input.url;
            return new Response('{"name":"RoboVolunteers"}', { status: 200 });
          },
        },
      }
    );

    assert.strictEqual(res.status, 200);
    assert.strictEqual(forwardedUrl, "https://robovolunteers.link/manifest.json");
  });
});
