import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { summariseBosses, summariseMonsters } from './aggregate.ts';
import { fetchRecentGames } from './chesscom.ts';
import { EnginePool } from './engine.ts';
import { toGameRecord } from './games.ts';
import { DEFAULT_SETTINGS, mineGame, type MineSettings, type MineStats } from './mine.ts';
import { reviewHtml } from './review.ts';
import type { GameRecord, MineOutput, Puzzle } from './types.ts';

const HELP = `Usage: pnpm mine <chess.com username> [options]

Reads your recent Chess.com games, finds the moves you got wrong, and writes
Blunder Dungeon puzzles to out/<username>/puzzles.json plus a review page.

Options
  --games N          Most recent games to read (default 200)
  --months N         Monthly archives to look through at most (default 6)
  --time-classes L   Comma list: bullet,blitz,rapid,daily (default blitz,rapid,daily)
  --threads N        Engines to run at once (default: CPU cores minus 2)
  --engine E         stockfish.js flavour (single, lite-single) or a path to a native Stockfish (default single)
  --scan-depth N     Depth of the quick pass (default ${DEFAULT_SETTINGS.scanDepth})
  --verify-depth N   Depth of the deep pass (default ${DEFAULT_SETTINGS.verifyDepth})
  --out DIR          Output folder (default out)
`;

async function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      games: { type: 'string', default: '200' },
      months: { type: 'string', default: '6' },
      'time-classes': { type: 'string', default: 'blitz,rapid,daily' },
      threads: { type: 'string', default: String(Math.max(1, os.cpus().length - 2)) },
      engine: { type: 'string', default: process.env.STOCKFISH_PATH ?? 'single' },
      'scan-depth': { type: 'string', default: String(DEFAULT_SETTINGS.scanDepth) },
      'verify-depth': { type: 'string', default: String(DEFAULT_SETTINGS.verifyDepth) },
      out: { type: 'string', default: 'out' },
      help: { type: 'boolean', short: 'h' },
    },
  });
  const username = positionals[0]?.trim().toLowerCase();
  if (values.help || !username) {
    process.stdout.write(HELP);
    process.exit(username ? 0 : 1);
  }

  const started = Date.now();
  const log = (msg: string) => process.stderr.write(msg + '\n');
  const settings: MineSettings = {
    ...DEFAULT_SETTINGS,
    scanDepth: Number(values['scan-depth']),
    verifyDepth: Number(values['verify-depth']),
  };
  const timeClasses = new Set(values['time-classes']!.split(',').map((s) => s.trim()));
  const cacheDir = path.join('cache', username);
  fs.mkdirSync(cacheDir, { recursive: true });

  const raw = await fetchRecentGames(username, {
    months: Number(values.months),
    maxGames: Number(values.games) * 2,
    cacheDir,
    log,
  });
  const games: GameRecord[] = raw
    .filter((g) => timeClasses.has(g.time_class))
    .map((g) => toGameRecord(g, username))
    .filter((g): g is GameRecord => g !== null)
    .slice(0, Number(values.games));
  log(`${games.length} games to analyse with ${values.threads} engines (${values.engine})`);
  if (games.length === 0) {
    log('No games matched. Try more --months or other --time-classes.');
    process.exit(1);
  }

  const pool = new EnginePool(Number(values.threads), values.engine!, path.join(cacheDir, 'evals.jsonl'));
  const stats: MineStats = { positionsScanned: 0, candidates: 0, multiAnswer: 0, rejected: {} };
  const puzzles: Puzzle[] = [];
  let done = 0;
  const progress = () => {
    const secs = (Date.now() - started) / 1000;
    process.stderr.write(`\rgames ${done}/${games.length} · positions ${stats.positionsScanned} · mistakes ${stats.candidates} · puzzles ${puzzles.length} · ${Math.round(secs)}s   `);
  };
  const timer = setInterval(progress, 1000);

  // A few games at a time keeps every engine busy without flooding the queue.
  const batch = Math.max(2, Number(values.threads));
  try {
    for (let i = 0; i < games.length; i += batch) {
      const found = await Promise.all(
        games.slice(i, i + batch).map(async (g) => {
          const ps = await mineGame(g, pool, settings, stats);
          done++;
          return ps;
        }),
      );
      puzzles.push(...found.flat());
    }
  } finally {
    clearInterval(timer);
    pool.close();
  }
  progress();
  process.stderr.write('\n');

  puzzles.sort((a, b) => b.playedAt.localeCompare(a.playedAt) || a.ply - b.ply);
  const out: MineOutput = {
    version: 1,
    username,
    generatedAt: new Date().toISOString(),
    settings: { ...settings, games: games.length, timeClasses: [...timeClasses], engine: values.engine },
    stats: {
      gamesRead: games.length,
      positionsScanned: stats.positionsScanned,
      candidates: stats.candidates,
      puzzles: puzzles.length,
      multiAnswer: stats.multiAnswer,
      rejected: stats.rejected,
      seconds: (Date.now() - started) / 1000,
    },
    puzzles,
    monsters: summariseMonsters(puzzles),
    bosses: summariseBosses(games, puzzles),
  };
  const dir = path.join(values.out!, username);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'puzzles.json'), JSON.stringify(out, null, 2));
  fs.writeFileSync(path.join(dir, 'review.html'), reviewHtml(out));
  log(`${puzzles.length} puzzles from ${games.length} games → ${path.resolve(dir)}`);
  for (const m of out.monsters) log(`  ${m.name}: ${m.puzzles}`);
  for (const b of out.bosses) log(`  ${b.name}: ${b.losses} losses (${b.status})`);
}

main().catch((err) => {
  process.stderr.write(`\n${err instanceof Error ? err.message : String(err)}\n`);
  process.exit(1);
});
