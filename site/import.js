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
  const field = document.getElementById("username");
  const form = document.getElementById("import-form");
  const intro = document.getElementById("intro");
  const instructions = intro.textContent;
  const feedback = document.getElementById("feedback");
  const analysis = document.getElementById("analysis");
  const bar = document.getElementById("mining");
  const message = document.getElementById("mining-message");
  const use = document.getElementById("use");
  const bundled = document.getElementById("bundled");
  const dismiss = document.getElementById("dismiss");
  let pending, selected;

  function reset() {
    intro.textContent = instructions;
    feedback.textContent = "";
    field.removeAttribute("aria-invalid");
    form.hidden = false;
    analysis.hidden = use.hidden = true;
    dismiss.textContent = "Close";
    selected = null;
  }
  function invalid(text) {
    field.setAttribute("aria-invalid", "true");
    feedback.textContent = text;
    field.focus();
  }
  field.addEventListener("invalid", event => {
    event.preventDefault();
    invalid(field.value ? "Use only letters, numbers, hyphens or underscores." : "Enter your Chess.com username.");
  });
  field.addEventListener("input", reset);
  dismiss.onclick = () => personal.close("cancel");
  bundled.onclick = () => personal.close("bundled");
  use.onclick = () => personal.close(JSON.stringify(selected));
  personal.addEventListener("close", () => {
    pending?.abort();
    pending = null;
    FS.writeFile(response, (personal.returnValue || "cancel") + "\n");
    reset();
    canvasElement.focus({ focusVisible: false });
  });

  form.addEventListener("submit", async event => {
    event.preventDefault();
    if (pending) return;
    const task = new AbortController();
    pending = task;
    reset();
    intro.textContent = "Chess.com games for " + field.value;
    form.hidden = true;
    bar.removeAttribute("value");
    analysis.hidden = false;
    dismiss.textContent = "Cancel";
    dismiss.focus();
    message.textContent = "Finding public games…";
    try {
      const { generate } = await import("/miner.js");
      await generate(field.value, task.signal, (completed, total, positions, pack) => {
        if (task.signal.aborted) return;
        bar.max = total;
        bar.value = completed;
        const count = pack.puzzles.length;
        const done = completed === total;
        message.textContent = done ? "Finished analyzing " + total + (total === 1 ? " game." : " games.")
          : "Game " + (completed + 1) + " of " + total + " · " + positions + " positions checked";
        if (count) {
          selected = pack;
          use.hidden = false;
          use.textContent = "Use " + count + (count === 1 ? " puzzle" : " puzzles") + (done ? "" : " now");
        }
      });
      if (!task.signal.aborted) {
        dismiss.textContent = "Close";
        use.focus();
      }
    } catch (error) {
      if (task.signal.aborted) return;
      reset();
      feedback.textContent = error instanceof TypeError ? "Couldn’t load the analyzer. Reload the game and try again." : error.message;
      field.focus();
    } finally {
      if (pending === task) pending = null;
    }
  });

  // The game posts a complete line only when the title button is pressed.
  if (FS.analyzePath(request).exists) FS.unlink(request);
  setInterval(() => {
    if (personal.open || !FS.analyzePath(request).exists) return;
    const line = FS.readFile(request, { encoding: "utf8" });
    if (!line.endsWith("\n")) return;
    FS.unlink(request);
    const { username, saved } = JSON.parse(line);
    reset();
    field.value = username || "";
    bundled.hidden = !username;
    document.getElementById("confirm-hint").hidden = !saved;
    personal.returnValue = "cancel";
    personal.showModal();
    field.select();
  }, 100);
}
