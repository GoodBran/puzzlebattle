import { createHash } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";

const base = "https://blunderdungeon-site.brancraft.workers.dev";
const { GITHUB_SHA: revision, DEPLOY_KEY } = process.env;
if (!DEPLOY_KEY || !/^[a-f0-9]{40}$/.test(revision)) throw new Error("Missing deployment key or commit");

async function send(path, body) {
  const res = await fetch(base + "/_release" + path, {
    method: body ? "PUT" : "GET", body, redirect: "error",
    headers: { Authorization: "Bearer " + DEPLOY_KEY, "User-Agent": "BlunderDungeonDeploy/1.0" },
    signal: AbortSignal.timeout(60000),
  });
  if (!res.ok) {
    const reason = res.headers.get("cf-mitigated") || res.headers.get("content-type");
    throw new Error(`Publish failed for ${path || "release"} (HTTP ${res.status}, ${reason}, ${res.headers.get("cf-ray")})`);
  }
  return res;
}

const previous = await (await send("")).json();
const uploaded = new Set(Object.values(previous.files));
const files = {};
const queue = [];
for (const entry of readdirSync("site/ci", { recursive: true, withFileTypes: true })) {
  if (!entry.isFile()) continue;
  const path = entry.parentPath + "/" + entry.name;
  const body = readFileSync(path);
  const digest = createHash("sha256").update(body).digest("hex");
  files[path.slice("site/ci".length)] = digest;
  if (!uploaded.has(digest)) {
    uploaded.add(digest);
    queue.push({ digest, body });
  }
}
console.log(`Uploading ${queue.length} changed files for ${revision}`);
await Promise.all(Array.from({ length: 5 }, async () => {
  while (queue.length) {
    const { digest, body } = queue.pop();
    await send("/" + digest, body);
  }
}));
await send("", JSON.stringify({ revision, files }));
const live = await send("");
if ((await live.json()).revision !== revision) throw new Error("Live revision mismatch");
console.log("Published https://blunderdungeon.goodbran.com/");
