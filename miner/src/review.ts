import { parseFen } from 'chessops/fen';
import type { MineOutput } from './types.ts';

const GLYPH: Record<string, string> = { k: '♚', q: '♛', r: '♜', b: '♝', n: '♞', p: '♟' };

function esc(s: string): string {
  return s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);
}

/** Static HTML board from a FEN, from `orientation`'s side, with `marks` (square names) highlighted. */
export function boardHtml(fen: string, orientation: 'white' | 'black', marks: string[]): string {
  const board = parseFen(fen).unwrap().board;
  const cells: string[] = [];
  for (let r = 7; r >= 0; r--) {
    for (let f = 0; f < 8; f++) {
      const rank = orientation === 'white' ? r : 7 - r;
      const file = orientation === 'white' ? f : 7 - f;
      const sq = rank * 8 + file;
      const name = 'abcdefgh'[file] + (rank + 1);
      const piece = board.get(sq);
      const cls = ['sq', (rank + file) % 2 === 0 ? 'd' : 'l', marks.includes(name) ? 'hi' : ''].join(' ');
      const glyph = piece ? `<span class="pc ${piece.color}">${GLYPH[piece.role === 'knight' ? 'n' : piece.role[0]]}</span>` : '';
      const coord = (f === 0 ? `<i class="rk">${rank + 1}</i>` : '') + (r === 0 ? `<i class="fl">${'abcdefgh'[file]}</i>` : '');
      cells.push(`<div class="${cls}">${glyph}${coord}</div>`);
    }
  }
  return `<div class="board">${cells.join('')}</div>`;
}

function pct(x: number): string {
  return `${Math.round(x * 100)}%`;
}

/** A page for checking puzzles by hand: try each one, reveal the answer, mark it fair or not. */
export function reviewHtml(out: MineOutput): string {
  const cards = out.puzzles
    .map((p, i) => {
      const marks = p.lastMove ? [p.lastMove.slice(0, 2), p.lastMove.slice(2, 4)] : [];
      const date = p.playedAt.slice(0, 10);
      const moveLabel = `${p.moveNumber}${p.color === 'white' ? '.' : '...'}`;
      return `
<article class="card" data-id="${esc(p.id)}">
  <div class="left">${boardHtml(p.fen, p.color, marks)}</div>
  <div class="right">
    <div class="eyebrow">#${i + 1} · ${esc(p.monster)} · ${esc(p.motifs.join(', '))}${p.timeTrouble ? ' · time trouble' : ''}</div>
    <h2>${p.color === 'white' ? 'White' : 'Black'} to move${p.kind === 'mate' ? ` · mate in ${p.mateIn}` : p.kind === 'defense' ? ' · find the defence' : ' · find the best move'}</h2>
    <p class="meta"><a href="${esc(p.gameUrl)}" target="_blank" rel="noopener">${esc(p.timeClass)} vs ${esc(p.opponent)} (${p.opponentRating})</a> · ${date} · ${p.result} · ${esc(p.opening ?? 'unknown opening')}</p>
    <p>You played <b class="bad">${moveLabel} ${esc(p.played.san)}</b>. Your chance of winning went from <b>${pct(p.winBefore)}</b> to <b>${pct(p.winAfter)}</b>.</p>
    <details><summary>Show the answer</summary><p class="sol">${esc(p.solutionSan.join(' '))}${p.alsoAccepted.length ? ` <span class="also">(also accepted: ${esc(p.alsoAccepted.join(', '))})</span>` : ''}</p></details>
    <div class="verdict" role="group" aria-label="Is this puzzle fair?">
      <button type="button" data-v="fair">Fair</button>
      <button type="button" data-v="unfair">Unfair</button>
      <button type="button" data-v="unsure">Unsure</button>
    </div>
    <label class="note">Note <input type="text" placeholder="Why? (optional)"></label>
  </div>
</article>`;
    })
    .join('');

  const monsters = out.monsters.map((m) => `<li><b>${esc(m.name)}</b> ${m.puzzles} puzzles from ${m.games} games</li>`).join('');
  const bosses = out.bosses.length
    ? out.bosses.map((b) => `<li><b>${esc(b.name)}</b> (${esc(b.openingFamily)} as ${b.color}) · ${b.losses} losses in ${b.games} games · ${b.status}</li>`).join('')
    : '<li>No opening has 4 or more losses yet.</li>';
  const rejected = Object.entries(out.stats.rejected).map(([k, v]) => `${esc(k)} ${v}`).join(' · ');

  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Puzzle review · ${esc(out.username)}</title>
<style>
:root{color-scheme:dark}
body{margin:0;background:#140809;color:#f3d9c4;font:16px/1.45 system-ui,sans-serif}
main{max-width:1040px;margin:0 auto;padding:32px 20px 80px}
h1{margin:0 0 4px;color:#ffc94a;font-size:32px}
a{color:#ffc94a}
.sum{display:flex;flex-wrap:wrap;gap:24px;background:#2a1012;border:2px solid #6e1f1c;padding:16px 20px;margin:20px 0}
.sum ul{margin:6px 0 0;padding-left:18px}
.sum h3{margin:0;font-size:14px;letter-spacing:.08em;color:#d39a86}
.bar{position:sticky;top:0;background:#140809;padding:10px 0;border-bottom:2px solid #6e1f1c;display:flex;gap:16px;align-items:center;z-index:2}
.bar button{margin-left:auto}
.card{display:flex;flex-wrap:wrap;gap:24px;padding:24px 0;border-bottom:1px solid #3a1416}
.left{flex:none}
.right{flex:1 1 360px;min-width:0}
.board{display:grid;grid-template-columns:repeat(8,44px);grid-template-rows:repeat(8,44px);border:4px solid #0a0304}
.sq{position:relative;display:flex;align-items:center;justify-content:center}
.sq.l{background:#e8b48f}.sq.d{background:#8f3b2b}
.sq.hi.l{background:#ffd166}.sq.hi.d{background:#e6a23c}
.pc{font-size:36px;line-height:1}
.pc.white{color:#fff1e2;text-shadow:0 0 2px #000,0 0 1px #000}
.pc.black{color:#1a0706}
.sq i{position:absolute;font-style:normal;font-size:10px;color:#2a0f0c}
.rk{left:2px;top:1px}.fl{right:3px;bottom:1px}
.eyebrow{font-size:13px;letter-spacing:.06em;color:#d39a86;text-transform:uppercase}
h2{margin:4px 0 6px;font-size:22px}
.meta{margin:0 0 8px;color:#d39a86;font-size:14px}
.bad{color:#ff6b5a}
.sol{font-size:18px;color:#9bd65a;font-weight:600}
.also{color:#d39a86;font-weight:400;font-size:14px}
summary{cursor:pointer;color:#ffc94a}
.verdict{display:flex;gap:8px;margin:12px 0 8px}
button{font:inherit;min-height:44px;padding:0 16px;background:#2a1012;color:#f3d9c4;border:2px solid #6e1f1c;cursor:pointer}
button[aria-pressed=true][data-v=fair]{background:#9bd65a;color:#0a0304;border-color:#9bd65a}
button[aria-pressed=true][data-v=unfair]{background:#ff4b3a;color:#0a0304;border-color:#ff4b3a}
button[aria-pressed=true][data-v=unsure]{background:#ffc94a;color:#0a0304;border-color:#ffc94a}
.note{display:flex;gap:8px;align-items:center;font-size:14px;color:#d39a86}
.note input{flex:1;min-height:40px;background:#0a0304;color:#f3d9c4;border:2px solid #6e1f1c;padding:0 10px;font:inherit}
</style></head>
<body><main>
<h1>Puzzle review · ${esc(out.username)}</h1>
<p>${out.stats.gamesRead} games read · ${out.stats.positionsScanned} positions scanned · ${out.stats.candidates} mistakes found · <b>${out.puzzles.length} puzzles</b> kept · ${Math.round(out.stats.seconds)} s</p>
<p style="color:#d39a86;font-size:14px">Rejected: ${rejected || 'none'}</p>
<section class="sum"><div><h3>MONSTERS</h3><ul>${monsters}</ul></div><div><h3>BOSSES</h3><ul>${bosses}</ul></div></section>
<div class="bar"><span id="count"></span><button type="button" id="export">Download my verdicts</button></div>
${cards}
</main>
<script>
const KEY = 'bd-review-' + ${JSON.stringify(out.username)};
const state = JSON.parse(localStorage.getItem(KEY) || '{}');
const save = () => { localStorage.setItem(KEY, JSON.stringify(state)); count(); };
function count() {
  const v = Object.values(state);
  const n = (k) => v.filter((x) => x.v === k).length;
  document.getElementById('count').textContent = v.filter((x) => x.v).length + ' of ${out.puzzles.length} reviewed · ' + n('fair') + ' fair · ' + n('unfair') + ' unfair · ' + n('unsure') + ' unsure';
}
for (const card of document.querySelectorAll('.card')) {
  const id = card.dataset.id;
  const s = state[id] || (state[id] = {});
  const buttons = card.querySelectorAll('.verdict button');
  const paint = () => buttons.forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.v === s.v)));
  buttons.forEach((b) => b.addEventListener('click', () => { s.v = s.v === b.dataset.v ? undefined : b.dataset.v; paint(); save(); }));
  const input = card.querySelector('.note input');
  input.value = s.note || '';
  input.addEventListener('input', () => { s.note = input.value; save(); });
  paint();
}
count();
document.getElementById('export').addEventListener('click', () => {
  const blob = new Blob([JSON.stringify(state, null, 2)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'review-' + ${JSON.stringify(out.username)} + '.json';
  a.click();
});
</script>
</body></html>`;
}
