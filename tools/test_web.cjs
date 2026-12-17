// Test the browser adapter without a DragonRuby installation or a network.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const { test } = require("node:test");
const vm = require("node:vm");

const script = fs.readFileSync(__dirname + "/../site/player.js", "utf8");
const folder = "/game/tmp/fish-web/";
const fen = "8/8/8/8/8/8/1k6/4K2R w - - 0 1";

function browser() {
  const files = new Map();
  const commands = [];
  const retry = { hidden: true };
  const page = {
    Module: { clickToPlayListener() {} },
    GDragonRubyWriteDir: "/game",
    FS: {
      analyzePath: path => ({ exists: files.has(path) }),
      readFile: path => files.get(path),
      writeFile: (path, value) => files.set(path, value),
      unlink: path => files.delete(path),
    },
    Worker: class {
      constructor() { page.worker = this; }
      postMessage(command) { commands.push(command); }
      terminate() { page.worker = null; }
    },
    setInterval: tick => { page.tick = tick; },
    clearInterval: () => { page.tick = null; },
    window: {},
    document: { getElementById: id => id === "retry" ? retry : { remove() {} } },
    canvasElement: { addEventListener() {}, focus() {} },
    progressElement: { removeAttribute() {} },
    statusElement: { textContent: "Downloading..." },
  };
  vm.runInNewContext(script + "\ninstallPlayer();", page);
  return { page, files, commands, retry };
}

test("waits for a complete request and returns the latest exact PV to the right position", () => {
  const { page, files, commands } = browser();
  files.set(folder + "response", "offline");
  page.Module.startClickToPlay();
  assert.equal(files.size, 0);
  files.set(folder + "request", fen);
  page.tick();
  assert.deepEqual(commands, []);
  files.set(folder + "request", fen + "\n");
  page.tick();
  assert.deepEqual(commands, ["uci"]);
  const send = data => page.worker.onmessage({ data });
  send("uciok");
  send("readyok");
  assert.deepEqual(commands.slice(-2), ["position fen " + fen, "go depth 14 movetime 300"]);
  send("info depth 9 seldepth 12 score cp 312 nodes 4321 pv h1h5");
  send("info depth 10 seldepth 15 score mate 8 nodes 9382 pv h1h2 b2c3");
  send("info depth 11 seldepth 16 score mate 7 lowerbound nodes 9456 pv h1h4");
  send("bestmove h1h2 ponder b2c3");
  assert.equal(files.get(folder + "response"), fen + "\n10 mate 8 h1h2");
  files.set(folder + "request", fen + "\n");
  page.tick();
  page.worker.onerror();
  assert.equal(files.get(folder + "response"), "offline");
  assert.equal(page.tick, null);
});

test("rejects extra engine commands", () => {
  const { page, files, commands } = browser();
  page.Module.startClickToPlay();
  files.set(folder + "request", fen + "\ngo infinite\n");
  page.tick();
  assert.deepEqual(commands, []);
  assert.equal(files.get(folder + "response"), "offline");
});

test("keeps a storage failure visible even if another progress event arrives", () => {
  const { page, retry } = browser();
  page.Module.setStatus("Couldn't open local database");
  page.Module.setStatus("Downloaded 5%");
  assert.equal(retry.hidden, false);
  assert.match(page.statusElement.textContent, /store game data/);
});
