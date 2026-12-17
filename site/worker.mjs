// The publisher can only upload content-addressed files and activate a release
// in this bucket. It has no access to the Cloudflare API or to other Workers.
const hash = /^[a-f0-9]{64}$/;
const types = {
  html: "text/html; charset=utf-8", js: "text/javascript", css: "text/css",
  json: "application/json", png: "image/png", wasm: "application/wasm",
  ogg: "audio/ogg", wav: "audio/wav", ttf: "font/ttf", rb: "text/plain", txt: "text/plain",
};
const headers = {
  "Cross-Origin-Opener-Policy": "same-origin",
  "Cross-Origin-Embedder-Policy": "require-corp",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "no-referrer",
  "Cache-Control": "no-cache",
};

// Only proxy the public archive index and monthly games for a single player.
// Keep usernames out of request URLs and release storage. Never pass cookies
// or other browser headers on to Chess.com.
async function publicGames(request) {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  if (request.headers.get("Origin") !== new URL(request.url).origin ||
      request.headers.get("Content-Type") !== "application/json") return new Response(null, { status: 403 });
  const size = Number(request.headers.get("Content-Length"));
  if (!size || size > 160) return new Response(null, { status: 413 });
  const { username, month } = await request.json().catch(() => null) || {};
  if (typeof username !== "string" || !/^[a-z0-9_-]{1,50}$/.test(username) ||
      typeof month !== "string" || !/^(archives|20\d\d\/(0[1-9]|1[0-2]))$/.test(month)) {
    return new Response(null, { status: 400 });
  }
  const url = "https://api.chess.com/pub/player/" + username + "/games/" + month;
  try {
    const res = await fetch(url, {
      headers: { Accept: "application/json", "User-Agent": "BlunderDungeon/1.0 (+https://github.com/GoodBran/puzzlebattle/issues)" },
      redirect: "manual", signal: AbortSignal.timeout(20000),
    });
    if (res.status === 404 || res.status === 429) return new Response(null, { status: res.status });
    if (res.ok && res.headers.get("Content-Type")?.includes("json")) {
      return new Response(res.body, { headers: { ...headers, "Content-Type": "application/json", "Cache-Control": "no-store" } });
    }
    return new Response(null, { status: 502, headers: { "X-Archive-Status": String(res.status) } });
  } catch (error) {
    return new Response(null, { status: 502, headers: { "X-Archive-Status": error.name } });
  }
}

async function publish(request, env, path) {
  const bytes = new TextEncoder();
  const supplied = bytes.encode(request.headers.get("Authorization") || "");
  const expected = bytes.encode("Bearer " + env.DEPLOY_KEY);
  if (!env.DEPLOY_KEY || supplied.length !== expected.length || !crypto.subtle.timingSafeEqual(supplied, expected)) {
    return new Response("Forbidden", { status: 403 });
  }
  const bucket = env.RELEASES;
  if (path === "/_release" && request.method === "GET") {
    const current = await bucket.get("current.json");
    return Response.json(current ? await current.json() : { files: {} }, { headers: { "Cache-Control": "no-store" } });
  }
  if (request.method !== "PUT") return new Response(null, { status: 405 });
  const id = path.slice("/_release/".length);
  if (hash.test(id)) {
    // R2 verifies the digest before storing the file, including on retries.
    await bucket.put("files/" + id, request.body, { sha256: id });
  } else if (path === "/_release") {
    const { revision, files } = await request.json();
    if (!/^[a-f0-9]{40}$/.test(revision) || !files?.["/index.html"] || !files["/manifest.json"] ||
        !Object.values(files).every(value => hash.test(value))) {
      return new Response("Invalid release", { status: 400 });
    }
    // The last write is the only one that makes a build visible to visitors.
    await bucket.put("current.json", JSON.stringify({ revision, files }));
  } else return new Response(null, { status: 404 });
  return new Response(null, { status: 204 });
}

export default {
  async fetch(request, env) {
    const { hostname, pathname } = new URL(request.url);
    // The public game domain uses browser challenges. Only the authenticated
    // upload API is available on the separate Workers CI hostname.
    if (hostname.endsWith(".workers.dev") && pathname.startsWith("/_release")) return publish(request, env, pathname);
    if (hostname !== "blunderdungeon.goodbran.com" || pathname.startsWith("/_release")) {
      return new Response("Not found", { status: 404 });
    }
    if (pathname === "/api/games") return publicGames(request);
    if (!["GET", "HEAD"].includes(request.method)) return new Response(null, { status: 405 });
    if (pathname === "/play" || pathname === "/play/") return Response.redirect(new URL("/", request.url));
    const path = ({ "/": "/index.html", "/credits": "/credits.html" })[pathname] || pathname;
    const release = await env.RELEASES.get("current.json");
    if (!release) return env.ASSETS.fetch(request);
    const { files, revision } = await release.json();
    if (path === "/version.json") return Response.json({ revision }, { headers });
    // The fixed DragonRuby web runtime stays in the published static assets.
    if (!files[path]) return env.ASSETS.fetch(request);
    const etag = '"' + files[path] + '"';
    const metadata = { ...headers, ETag: etag, "X-Game-Revision": revision,
      "Content-Type": types[path.split(".").pop()] || "application/octet-stream" };
    if (request.headers.get("If-None-Match") === etag) return new Response(null, { status: 304, headers: metadata });
    const asset = await env.RELEASES.get("files/" + files[path]);
    if (!asset) return new Response("Missing asset", { status: 503 });
    return new Response(request.method === "HEAD" ? null : asset.body, { headers: metadata });
  },
};
