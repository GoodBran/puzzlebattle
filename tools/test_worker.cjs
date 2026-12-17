const assert = require("node:assert/strict");
const { test } = require("node:test");

const origin = "https://blunderdungeon.goodbran.com";
const api = origin + "/api/games";

async function games(username, month, source = origin) {
  const { default: worker } = await import("../site/worker.mjs");
  const body = JSON.stringify({ username, month });
  const headers = { Origin: source, "Content-Type": "application/json", "Content-Length": String(body.length), Cookie: "test=private" };
  return worker.fetch(new Request(api, { method: "POST", headers, body }), {});
}

test("only the two public game archive paths are available from the game", async t => {
  const request = t.mock.method(global, "fetch", async () => Response.json({ games: [] }));
  assert.equal((await games("test", "archives", "https://other.example")).status, 403);
  assert.equal((await games("test/other", "archives")).status, 400);
  assert.equal((await games("test", "2024/13")).status, 400);
  assert.equal((await games("test", "https://other.example")).status, 400);
  assert.equal(request.mock.callCount(), 0);
  const result = await games("test-a_5", "2025/02");
  assert.deepEqual(await result.json(), { games: [] });
  assert.equal(result.headers.get("Cache-Control"), "no-store");
  const [url, init] = request.mock.calls[0].arguments;
  assert.equal(url, "https://api.chess.com/pub/player/test-a_5/games/2025/02");
  assert.equal(init.redirect, "manual");
  assert.equal(new Headers(init.headers).get("Cookie"), null);
  assert.match(init.headers["User-Agent"], /BlunderDungeon/);
});

test("passes through API limits and never serves upstream HTML or redirects", async t => {
  let status = 429;
  t.mock.method(global, "fetch", async () => new Response("<html>", { status }));
  for (status of [429, 404, 302, 200]) {
    const result = await games("test", "archives");
    assert.equal(result.status, status >= 400 ? status : 502);
    assert.equal(await result.text(), "");
  }
});

test("the upload host does not serve game files or archives, and publication is private", async () => {
  const { default: worker } = await import("../site/worker.mjs");
  const publisher = "https://blunderdungeon-site.brancraft.workers.dev";
  for (const path of ["/", "/api/games", "/version.json"]) {
    assert.equal((await worker.fetch(new Request(publisher + path), {})).status, 404);
  }
  assert.equal((await worker.fetch(new Request(origin + "/_release"), {})).status, 404);
  assert.equal((await worker.fetch(new Request(publisher + "/_release"), {})).status, 403);
});

test("serves the active release with isolation headers, ETags and a static engine fallback", async () => {
  const { default: worker } = await import("../site/worker.mjs");
  const revision = "a".repeat(40);
  const digest = "b".repeat(64);
  const env = {
    RELEASES: {
      get: async key => {
        if (key === "current.json") return Response.json({ revision, files: { "/index.html": digest } });
        assert.equal(key, "files/" + digest);
        return new Response("game");
      },
    },
    ASSETS: { fetch: async () => new Response("engine") },
  };
  const get = (path, headers) => worker.fetch(new Request(origin + path, { headers }), env);
  const page = await get("/");
  assert.equal(await page.text(), "game");
  assert.equal(page.headers.get("Cross-Origin-Opener-Policy"), "same-origin");
  assert.equal(page.headers.get("Cross-Origin-Embedder-Policy"), "require-corp");
  assert.equal(page.headers.get("X-Game-Revision"), revision);
  assert.equal((await get("/", { "If-None-Match": page.headers.get("ETag") })).status, 304);
  assert.deepEqual(await (await get("/version.json")).json(), { revision });
  assert.equal(await (await get("/dragonruby-wasm.js")).text(), "engine");
});
