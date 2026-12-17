function connectStockfish() {
  const folder = GDragonRubyWriteDir + "/tmp/fish-web";
  const request = folder + "/request";
  const response = folder + "/response";
  for (const file of [request, response]) {
    if (FS.analyzePath(file).exists) FS.unlink(file);
  }

  let worker, position, score;
  function offline() {
    clearInterval(timer);
    worker?.terminate();
    FS.writeFile(response, "offline");
  }
  function search() {
    worker.postMessage("position fen " + position);
    worker.postMessage("go depth 14 movetime 300");
  }
  function receive({ data }) {
    if (data === "uciok") {
      worker.postMessage("setoption name Hash value 16");
      worker.postMessage("isready");
    } else if (data === "readyok") {
      search();
    } else if (data.startsWith("bestmove ")) {
      if (!score) return offline();
      FS.writeFile(response, position + "\n" + score);
      position = score = null;
    } else if (data.startsWith("info depth ") && !data.includes("bound")) {
      const result = data.match(/^info depth (\d+) .*?score (cp|mate) (-?\d+) .*?pv ([a-h][1-8][a-h][1-8][qrbn]?)\b/);
      if (result) score = result.slice(1).join(" ");
    }
  }

  // Only load the engine when the player first needs a position scored.
  const timer = setInterval(() => {
    if (position || !FS.analyzePath(request).exists) return;
    // DragonRuby writes from another thread. Wait for the complete line
    // before consuming the file, just like the desktop launcher.
    const line = FS.readFile(request, { encoding: "utf8" });
    if (!line.endsWith("\n")) return;
    position = line.slice(0, -1);
    FS.unlink(request);
    if (!/^[prnbqkPRNBQK1-8/]+ [wb] [-KQkq]+ (-|[a-h][36]) \d+ \d+$/.test(position)) return offline();
    if (worker) return search();
    try {
      worker = new Worker("/stockfish/stockfish-19-lite-single.js");
      worker.onmessage = receive;
      worker.onerror = offline;
      worker.postMessage("uci");
    } catch {
      offline();
    }
  }, 50);
}

function installPlayer() {
  // DragonRuby loads its WASM module asynchronously. Pass the same mailbox
  // argument that the desktop launcher uses, within the tab's virtual disk.
  Module.arguments = [".", "--fish", "fish-web"];

  canvasElement.addEventListener("contextmenu", event => event.preventDefault());
  progressElement.hidden = false;
  progressElement.removeAttribute("value");
  const retry = document.getElementById("retry");
  Module.setStatus = text => {
    if (!text || !retry.hidden) return;
    const progress = text.match(/(\d+)%/);
    let message = "Opening the dungeon…";
    if (progress) {
      const preparing = text.startsWith("Preparing");
      progressElement.value = (preparing ? 90 : 0) + Number(progress[1]) * (preparing ? 0.1 : 0.9);
      message = preparing ? "Setting up the board…" : "Loading the dungeon…";
    } else if (/failed|error|corrupt|timeout|abort|couldn't|exception|doesn't have/i.test(text)) {
      progressElement.hidden = true;
      retry.hidden = false;
      if (/database/i.test(text)) {
        message = "Allow this site to store game data in your browser, then reload.";
      } else if (/WebAssembly|SharedArrayBuffer/i.test(text)) {
        message = "Open the game in a recent browser that supports WebAssembly and shared memory.";
      } else {
        message = "The dungeon couldn’t load. Check your connection and try again.";
      }
    }
    if (statusElement.textContent !== message) statusElement.textContent = message;
  };
  // The loader checks browser support synchronously, before installing these hooks.
  Module.setStatus(statusElement.textContent);
  Module.onAbort = () => Module.setStatus("Startup aborted");

  // Emscripten throws "unwind" when handing control to its async frame loop.
  // Keep the loader's error reporting for actual startup failures.
  const reportError = window.onerror;
  window.onerror = (message, source, line, column, error) => {
    if (error === "unwind" && source.endsWith("/dragonruby-wasm.js")) return true;
    return reportError(message, source, line, column, error);
  };

  // The game already has its own interactive title screen.
  Module.startClickToPlay = () => {
    canvasElement.focus({ focusVisible: false });
    Module.clickToPlayListener();
    document.getElementById("loading").remove();
    // The runtime mounts persistent storage when the game starts.
    connectStockfish();
    window.connectPuzzleImport?.();
  };
}
