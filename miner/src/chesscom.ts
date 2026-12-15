import fs from 'node:fs';
import path from 'node:path';

/** One game as the Chess.com monthly archive returns it (only the fields we use). */
export interface ChessComGame {
  url: string;
  uuid?: string;
  pgn?: string;
  time_control: string;
  time_class: string;
  end_time: number;
  rated: boolean;
  rules: string;
  eco?: string;
  white: { username: string; rating: number; result: string };
  black: { username: string; rating: number; result: string };
}

const API = 'https://api.chess.com/pub/player';
const HEADERS = { 'User-Agent': 'blunder-dungeon-miner/0.1', Accept: 'application/json' };

async function getJson<T>(url: string): Promise<T> {
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(url, { headers: HEADERS, signal: AbortSignal.timeout(30_000) });
    if (res.status === 429 && attempt < 4) {
      await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
      continue;
    }
    if (res.status === 404) throw new Error(`Chess.com has no player or archive at ${url}`);
    if (!res.ok) throw new Error(`Chess.com returned HTTP ${res.status} for ${url}`);
    return (await res.json()) as T;
  }
}

/**
 * Newest games first, up to `maxGames`, from at most `months` monthly archives.
 * Past months are cached on disk because they never change; the current month is always refetched.
 */
export async function fetchRecentGames(
  username: string,
  opts: { months: number; maxGames: number; cacheDir: string; log: (msg: string) => void },
): Promise<ChessComGame[]> {
  const user = username.trim().toLowerCase();
  const { archives } = await getJson<{ archives: string[] }>(`${API}/${encodeURIComponent(user)}/games/archives`);
  const now = new Date();
  const thisMonth = `${now.getUTCFullYear()}/${String(now.getUTCMonth() + 1).padStart(2, '0')}`;
  fs.mkdirSync(opts.cacheDir, { recursive: true });

  const games: ChessComGame[] = [];
  for (const archiveUrl of [...archives].reverse().slice(0, opts.months)) {
    const ym = archiveUrl.slice(-7);
    const file = path.join(opts.cacheDir, `${ym.replace('/', '-')}.json`);
    let monthGames: ChessComGame[];
    if (ym !== thisMonth && fs.existsSync(file)) {
      monthGames = JSON.parse(fs.readFileSync(file, 'utf8')) as ChessComGame[];
    } else {
      opts.log(`fetching ${ym}`);
      monthGames = (await getJson<{ games: ChessComGame[] }>(archiveUrl)).games ?? [];
      fs.writeFileSync(file, JSON.stringify(monthGames));
    }
    games.push(...monthGames.toSorted((a, b) => b.end_time - a.end_time));
    if (games.length >= opts.maxGames) break;
  }
  return games.slice(0, opts.maxGames);
}
