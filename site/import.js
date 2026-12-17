// Register before the runtime so typing in the dialog never triggers game shortcuts.
const personal = document.getElementById("personal");
for (const event of ["keydown", "keyup", "keypress"]) {
  window.addEventListener(event, e => {
    if (personal.open) e.stopImmediatePropagation();
  }, true);
}

function connectPuzzleImport() {
  const folder = GDragonRubyWriteDir + "/tmp/fish-web";
  const request = folder + "/import";
  const response = folder + "/library";
  const element = id => document.getElementById(id);
  const field = element("username");
  const form = element("import-form");
  const choice = form.elements.namedItem("games");
  const feedback = element("feedback");
  const analysis = element("analysis");
  const bar = element("mining");
  const message = element("mining-message");
  const use = element("use");
  const saved = element("saved-player");
  const play = element("play-saved");
  const back = element("back");
  const dismiss = element("dismiss");
  const puzzles = n => n + (n === 1 ? " puzzle" : " puzzles");
  let pending, library, profiles = [], playableSize;

  function clearError() {
    feedback.textContent = "";
    field.removeAttribute("aria-invalid");
  }

  function showOptions() {
    const profile = profiles.find(p => p.user === field.value.toLowerCase());
    const same = profile && String(profile.limit) === choice.value;
    element("generate").textContent = same && !profile.finished ? "Resume" : profile ? "Update" : "Generate";
    element("advice").textContent = choice.value === "all" ? "All games can take hours. Pause anytime."
      : profile ? "Only new games need analysis. Saved puzzles stay available."
      : "Find missed tactics in your recent public games.";
  }

  function selectPlayer(profile) {
    saved.value = profile.user;
    field.value = profile.username;
    choice.value = String(profile.limit);
    play.disabled = !profile.puzzles;
    element("shuffle").hidden = profile.puzzles <= playableSize;
    clearError();
    showOptions();
  }

  function startTask() {
    pending?.abort();
    pending = new AbortController();
    return pending.signal;
  }

  function showError(error) {
    if (error.name === "QuotaExceededError") feedback.textContent = "Browser storage is full. Free up space and resume.";
    else if (error instanceof DOMException) feedback.textContent = "Couldn’t open saved puzzles. Check browser storage.";
    else feedback.textContent = error instanceof TypeError ? "Couldn’t load the analyzer. Reload the game and try again." : error.message;
  }

  async function setup(legacy) {
    const signal = startTask();
    clearError();
    library = null;
    profiles = [];
    element("setup").hidden = false;
    element("collection").hidden = analysis.hidden = true;
    dismiss.textContent = "Close";
    element("generate").disabled = true;
    showOptions();
    try {
      const miner = await import("/miner.js");
      const players = await miner.Library.players(legacy);
      if (signal.aborted) return;
      playableSize = miner.playableSize;
      profiles = players;
      saved.replaceChildren(...players.map(profile => {
        const info = profile.puzzles ? puzzles(profile.puzzles) : profile.games + " checked";
        return new Option(profile.username + " · " + info + (profile.finished ? "" : " · Paused"), profile.user);
      }));
      element("collection").hidden = !players.length;
      if (players.length) {
        // Loading saved data must not overwrite a name already typed.
        const typed = field.value;
        selectPlayer(players.find(p => p.user === typed.toLowerCase()) || players[0]);
        if (typed && typed.toLowerCase() !== saved.value) field.value = typed;
        if (!typed && document.activeElement === field) field.select();
        showOptions();
      }
      element("generate").disabled = false;
    } catch (error) {
      if (!signal.aborted) showError(error);
    }
  }

  field.addEventListener("invalid", event => {
    event.preventDefault();
    field.setAttribute("aria-invalid", "true");
    feedback.textContent = field.value ? "Use only letters, numbers, hyphens or underscores." : "Enter your Chess.com username.";
    field.focus();
  });
  field.addEventListener("input", () => {
    clearError();
    const profile = profiles.find(p => p.user === field.value.toLowerCase());
    if (profile) selectPlayer(profile);
    else showOptions();
  });
  form.addEventListener("change", showOptions);
  saved.onchange = () => selectPlayer(profiles[saved.selectedIndex]);
  dismiss.onclick = () => personal.close("cancel");
  element("bundled").onclick = () => personal.close("bundled");
  use.onclick = () => personal.close(JSON.stringify(library.pack()));
  back.onclick = () => { setup(); field.focus(); };
  play.onclick = async () => {
    const signal = startTask();
    const player = saved.value;
    play.disabled = true;
    try {
      const { Library } = await import("/miner.js");
      const stored = await Library.load(player, signal);
      if (!signal.aborted && player === saved.value) personal.close(JSON.stringify(stored.pack()));
    } catch (error) {
      if (!signal.aborted) showError(error);
    } finally {
      if (!signal.aborted && player === saved.value) play.disabled = false;
    }
  };
  personal.addEventListener("close", () => {
    pending?.abort();
    library = null;
    FS.writeFile(response, (personal.returnValue || "cancel") + "\n");
    personal.returnValue = "";
    canvasElement.focus({ focusVisible: false });
  });

  form.addEventListener("submit", async event => {
    event.preventDefault();
    if (element("generate").disabled) return;
    const signal = startTask();
    const limit = choice.value === "all" ? "all" : Number(choice.value);
    clearError();
    element("setup").hidden = use.hidden = back.hidden = true;
    element("scan-player").textContent = field.value + " · " + (limit === "all" ? "All games" : "Latest " + limit + " games");
    bar.removeAttribute("value");
    bar.setAttribute("aria-label", limit === "all" ? "Monthly archives checked" : "Games checked");
    analysis.hidden = false;
    dismiss.textContent = "Pause";
    dismiss.focus();
    message.textContent = "Finding public games…";
    try {
      const { generate } = await import("/miner.js");
      await generate(field.value, limit, signal, scan => {
        if (signal.aborted) return;
        library = scan.library;
        const count = library.profile.puzzles;
        const games = scan.checked + (scan.checked === 1 ? " game" : " games");
        const all = limit === "all";
        bar.max = all ? scan.archives : limit;
        bar.value = scan.done ? bar.max : all ? scan.archive : scan.checked;
        const counter = all ? games + " checked · Month " + Math.min(scan.archive + 1, scan.archives) + " of " + scan.archives
          : scan.checked + " of " + limit + " games checked";
        message.textContent = scan.done ? games + " checked · " + scan.reused + " reused · " + puzzles(count) + " saved"
          : counter + " · " + scan.positions + " positions analyzed";
        if (count) {
          use.hidden = false;
          use.textContent = count > playableSize ? "Play " + playableSize + " of " + count + " saved"
            : "Use " + puzzles(count) + (scan.done ? "" : " now");
        } else if (scan.done) {
          message.textContent = games + " checked. No clear missed tactics found. Try more games or another player.";
        }
      });
    } catch (error) {
      if (!signal.aborted) {
        message.textContent = "Analysis stopped. Finished games are saved.";
        showError(error);
      }
    } finally {
      if (!signal.aborted) {
        dismiss.textContent = "Close";
        back.hidden = false;
        (use.hidden ? back : use).focus();
      }
    }
  });

  // The game posts a complete line only when the title button is pressed.
  if (FS.analyzePath(request).exists) FS.unlink(request);
  setInterval(() => {
    if (personal.open || !FS.analyzePath(request).exists) return;
    const line = FS.readFile(request, { encoding: "utf8" });
    if (!line.endsWith("\n")) return;
    FS.unlink(request);
    const info = JSON.parse(line);
    field.value = "";
    choice.value = "20";
    element("bundled").hidden = !info.username;
    element("confirm-hint").hidden = !info.saved;
    let legacy;
    if (info.username) {
      const path = GDragonRubyWriteDir + "/data/puzzles.json";
      if (FS.analyzePath(path).exists) legacy = JSON.parse(FS.readFile(path, { encoding: "utf8" }));
    }
    setup(legacy);
    personal.returnValue = "cancel";
    personal.showModal();
  }, 100);
}
