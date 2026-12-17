// Browser entry point. Only the public archive fetch and Stockfish transport
// differ from the desktop miner. PGN parsing, puzzle selection and tags are shared.
import type { ChessComGame } from './chesscom.ts';
import type { AnalyseOptions } from './engine.ts';
import { gameId, toGameRecord } from './games.ts';
import { Library, type Limit } from './library.ts';
import { DEFAULT_SETTINGS, mineGame } from './mine.ts';
import type { EngineLine } from './types.ts';
import { parseInfo } from './uci.ts';

export { Library, playableSize } from './library.ts';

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

export interface Scan {
  library: Library;
  checked: number;
  reused: number;
  positions: number;
  archive: number;
  archives: number;
  done: boolean;
}

// Stream the archive one month and one game at a time. Counts include
// previously analyzed games in the requested window, so 20 → 50 adds 30.
export async function generate(username: string, limit: Limit, signal: AbortSignal, update: (scan: Scan) => void) {
  if (!/^[a-z0-9_-]{1,50}$/i.test(username)) throw new Error('Enter a Chess.com username.');
  if (![20, 50, 100, 'all'].includes(limit)) throw new Error('Choose how many games to analyze.');
  signal.throwIfAborted();
  const library = await Library.load(username, signal);
  const { user } = library.profile;
  const index: { archives: string[] } = await fetchArchive(user, 'archives', signal);
  const months = [...new Set(index.archives.map(url => url.match(/\/(20\d\d\/(?:0[1-9]|1[0-2]))$/)?.[1])
    .filter((month): month is string => !!month))].sort().reverse();
  const target = limit === 'all' ? Infinity : limit;
  const thisMonth = new Date().toISOString().slice(0, 7).replace('-', '/');
  const stats = { positionsScanned: 0, candidates: 0, multiAnswer: 0, rejected: {} };
  const visited = new Set<string>();
  let engine: BrowserEngine | undefined;
  let checked = 0, reused = 0, archive = 0;
  library.profile.limit = limit;
  // Remember an expanded scan even if it stops before the first new
  // position finishes. Never create empty profiles for unknown players.
  if (library.ids.size && months.length) await library.checkpoint(false);
  signal.throwIfAborted();

  function progress(done = false) {
    update({ library, checked, reused, positions: engine?.count ?? 0, archive, archives: months.length, done });
  }

  const stop = () => engine?.close();
  signal.addEventListener('abort', stop);
  try {
    for (; archive < months.length && checked < target; archive++) {
      signal.throwIfAborted();
      const month = months[archive];
      progress();
      // Recheck the newest archive for recent games. Older, fully scanned
      // months need neither another download nor another Stockfish pass.
      const cached = library.profile.fullMonths.get(month);
      if (archive > 0 && cached !== undefined) {
        const count = Math.min(target - checked, cached);
        checked += count;
        reused += count;
        continue;
      }
      const { games }: { games: ChessComGame[] } = await fetchArchive(user, month, signal);
      const before = checked;
      games.sort((a, b) => b.end_time - a.end_time);
      for (const raw of games) {
        signal.throwIfAborted();
        if (!raw.url || !raw.pgn || raw.rules !== 'chess' || !raw.end_time || raw.pgn.includes('[SetUp "1"]')) continue;
        const id = gameId(raw);
        if (!id || visited.has(id)) continue;
        const known = library.ids.has(id);
        if (known) {
          reused++;
        } else {
          let game;
          try {
            game = toGameRecord(raw, username);
          } catch {
            continue; // Skip a malformed PGN without losing this month.
          }
          if (!game || game.moves.length < 4) continue;
          engine ??= new BrowserEngine(progress);
          const puzzles = await mineGame(game, engine, settings, stats);
          signal.throwIfAborted();
          await library.record(game, puzzles);
        }
        visited.add(id);
        checked++;
        if (!known || checked % 50 === 0) progress();
        if (checked === target) break;
      }
      if (checked < target && month < thisMonth) {
        library.profile.fullMonths.set(month, checked - before);
        if (checked) await library.checkpoint(false);
      }
    }
    signal.throwIfAborted();
    if (!checked) throw new Error('No finished standard chess games found. Try a different username.');
    await library.checkpoint(true);
    progress(true);
  } finally {
    signal.removeEventListener('abort', stop);
    stop();
  }
}
