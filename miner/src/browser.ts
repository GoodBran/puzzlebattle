// Browser entry point. Only the public archive fetch and Stockfish transport
// differ from the desktop miner. PGN parsing, puzzle selection and tags are shared.
import { summariseBosses } from './aggregate.ts';
import type { ChessComGame } from './chesscom.ts';
import type { AnalyseOptions } from './engine.ts';
import { toGameRecord } from './games.ts';
import { DEFAULT_SETTINGS, mineGame } from './mine.ts';
import type { EngineLine, GameRecord, Puzzle } from './types.ts';
import { parseInfo } from './uci.ts';

const limit = 20;
const settings = { ...DEFAULT_SETTINGS, scanDepth: 8, verifyDepth: 13 };
const engineError = 'Stockfish could not finish. Reload the game and try again.';

async function fetchArchive(username: string, month: string, signal: AbortSignal) {
  const controller = new AbortController();
  const cancel = () => controller.abort();
  signal.throwIfAborted();
  signal.addEventListener('abort', cancel);
  const timeout = setTimeout(cancel, 30000);
  try {
    const res = await fetch('/api/games', {
      method: 'POST',
      credentials: 'omit',
      signal: controller.signal,
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username, month }),
    });
    if (res.status === 404) throw new Error('Player not found. Check the username and try again.');
    if (res.status === 429) throw new Error('Chess.com is busy. Wait a minute and try again.');
    if (!res.ok) throw new Error('Chess.com couldn’t return these games. Please try again later.');
    return await res.json();
  } catch (error) {
    signal.throwIfAborted();
    if (error instanceof TypeError || error instanceof SyntaxError || controller.signal.aborted) {
      throw new Error('Couldn’t reach Chess.com. Check your connection and try again.');
    }
    throw error;
  } finally {
    clearTimeout(timeout);
    signal.removeEventListener('abort', cancel);
  }
}

export async function recentGames(username: string, signal: AbortSignal) {
  if (!/^[a-z0-9_-]{1,50}$/i.test(username)) throw new Error('Enter a Chess.com username.');
  const user = username.toLowerCase();
  const { archives } = await fetchArchive(user, 'archives', signal);
  const records: GameRecord[] = [];
  // Request months serially. Never follow an arbitrary URL from the response.
  for (const url of archives.slice(-6).reverse()) {
    const month = url.match(/\/(\d{4}\/\d{2})$/)?.[1];
    if (!month) continue;
    const { games }: { games: ChessComGame[] } = await fetchArchive(user, month, signal);
    for (const game of games.sort((a, b) => b.end_time - a.end_time)) {
      if (!game.pgn || game.rules !== 'chess' || !game.end_time || game.pgn.includes('[SetUp "1"]')) continue;
      try {
        const record = toGameRecord(game, username);
        if (record && record.moves.length >= 4) records.push(record);
      } catch {
        // Skip a malformed PGN without losing other games in that month.
      }
      if (records.length === limit) return records;
    }
  }
  if (!records.length) throw new Error('No finished standard chess games found. Try a different username.');
  return records;
}

// mineGame can queue many positions at once. A single browser worker must
// finish each UCI command before its MultiPV setting or position can change.
class BrowserEngine {
  private worker = new Worker('/stockfish/stockfish-19-lite-single.js');
  private queue: Promise<unknown>;
  private fail?: () => void;
  private stopped = false;
  count = 0;

  constructor(private progress: () => void) {
    this.worker.onerror = () => this.close();
    this.queue = this.command(['uci'], 'uciok')
      .then(() => this.command(['setoption name Hash value 16', 'isready'], 'readyok'));
  }

  private command(commands: string[], end: string, info?: (text: string) => void): Promise<void> {
    return new Promise((resolve, reject) => {
      if (this.stopped) return reject(new Error(engineError));
      const timeout = setTimeout(() => this.close(), 20000);
      this.fail = () => {
        clearTimeout(timeout);
        reject(new Error(engineError));
      };
      this.worker.onmessage = ({ data }) => {
        if (data.startsWith(end)) {
          clearTimeout(timeout);
          this.fail = undefined;
          resolve();
        } else if (data.startsWith('info depth ')) info?.(data);
      };
      for (const command of commands) this.worker.postMessage(command);
    });
  }

  analyse(fen: string, opts: AnalyseOptions) {
    const job = this.queue.then(async () => {
      const lines = new Map<number, EngineLine>();
      await this.command([
        'setoption name MultiPV value ' + opts.multipv,
        'position fen ' + fen,
        'go depth ' + opts.depth,
      ], 'bestmove ', text => {
        const parsed = parseInfo(text);
        if (parsed) lines.set(parsed.multipv, parsed.line);
      });
      if (++this.count % 8 === 0) this.progress();
      return [...lines.entries()].sort(([a], [b]) => a - b).map(([, line]) => line);
    });
    this.queue = job;
    return job;
  }

  close() {
    this.stopped = true;
    this.worker.terminate();
    this.fail?.();
  }
}

export async function generate(username: string, signal: AbortSignal,
  update: (completed: number, total: number, positions: number, pack: ReturnType<typeof library>) => void) {
  const games = await recentGames(username, signal);
  signal.throwIfAborted();
  const puzzles: Puzzle[] = [];
  const seen = new Set<string>();
  const stats = { positionsScanned: 0, candidates: 0, multiAnswer: 0, rejected: {} };
  let completed = 0;
  const progress = () => update(completed, games.length, engine.count, library(username, games.slice(0, completed), puzzles));
  const engine = new BrowserEngine(progress);
  const stop = () => engine.close();
  signal.addEventListener('abort', stop);
  try {
    progress();
    for (const game of games) {
      signal.throwIfAborted();
      for (const puzzle of await mineGame(game, engine, settings, stats)) {
        const position = puzzle.fen.split(' ').slice(0, 4).join(' ');
        if (seen.has(position)) continue;
        seen.add(position);
        puzzles.push(puzzle);
      }
      completed++;
      progress();
    }
    if (!puzzles.length) throw new Error('No clear missed tactics found in these games. Try another player or play more games first.');
  } finally {
    signal.removeEventListener('abort', stop);
    stop();
  }
}

function library(username: string, games: GameRecord[], puzzles: Puzzle[]) {
  return { username, puzzles, bosses: summariseBosses(games, puzzles) };
}
