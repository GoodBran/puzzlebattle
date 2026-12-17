import 'fake-indexeddb/auto';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { generate, Library, playableSize, type Scan } from '../src/browser.ts';
import type { ChessComGame } from '../src/chesscom.ts';
import type { Limit } from '../src/library.ts';
import type { Puzzle } from '../src/types.ts';

function game(id: number, username = 'sample'): ChessComGame {
  return {
    rules: 'chess', time_class: 'rapid', time_control: '600', end_time: id, rated: true,
    url: 'https://www.chess.com/game/live/' + id, pgn: '1. e4 e5 2. Nf3 Nc6 1-0',
    white: { username, rating: 1500, result: 'win' },
    black: { username: 'Knight_1', rating: 1460, result: 'resigned' },
  };
}

const missedMate = '1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. d3 g6 5. Qd1 0-1';
const signal = () => new AbortController().signal;
const startEngine = vi.fn();

// Keep the real message queue, PGN parser, miner and IndexedDB path.
// Only the engine's evaluations and the public archive are fixtures.
class Worker {
  private position = '';
  onmessage?: (event: { data: string }) => void;
  constructor() { startEngine(); }
  postMessage(command: string) {
    const send = (data: string) => queueMicrotask(() => this.onmessage?.({ data }));
    if (command === 'uci') send('uciok');
    if (command === 'isready') send('readyok');
    if (command.startsWith('position')) this.position = command;
    if (command.startsWith('go')) {
      if (this.position.includes(' w ') && this.position.endsWith(' 4')) {
        send('info depth 13 multipv 1 score mate 1 pv h5f7');
      } else send('info depth 8 multipv 1 score cp 0 pv a2a3');
      send('bestmove a2a3');
    }
  }
  terminate() {}
}

function fixtures(data: Record<string, ChessComGame[]>) {
  const calls: string[] = [];
  vi.stubGlobal('fetch', async (url: string, options: RequestInit) => {
    expect(url).toBe('/api/games');
    expect(options.credentials).toBe('omit');
    const { username, month } = JSON.parse(String(options.body));
    calls.push(username + '/' + month);
    return Response.json(month === 'archives'
      ? { archives: Object.keys(data).map(key => 'https://api.chess.com/pub/player/' + username + '/games/' + key) }
      : { games: data[month] });
  });
  return calls;
}

async function scan(username: string, limit: Limit = 20) {
  let last!: Scan;
  await generate(username, limit, signal(), current => { last = current; });
  return last;
}

beforeEach(() => {
  startEngine.mockClear();
  vi.stubGlobal('Worker', Worker);
});
afterEach(() => vi.unstubAllGlobals());

describe('browser puzzle import', () => {
  it('uses the player’s side and takes 20 newest eligible games across monthly archives', async () => {
    const calls = fixtures({
      '2025/01': [],
      '2025/02': Array.from({ length: 30 }, (_, i) => game(i + 1)),
      '2025/03': [game(40), game(40), { ...game(41), rules: 'chess960' }, { ...game(42), pgn: '' },
        game(0), { ...game(43), black: game(43).white }, { ...game(44), pgn: '[SetUp "1"]\n\n' + game(44).pgn }],
    });
    const { library, checked } = await scan('KNIGHT_1');
    expect(checked).toBe(20);
    expect([...library.ids]).toEqual(['40', ...Array.from({ length: 19 }, (_, i) => String(30 - i))]);
    expect(calls).toEqual(['knight_1/archives', 'knight_1/2025/03', 'knight_1/2025/02']);
  });

  it('expands 20 → 50 → 100 → all, then reuses every game including those without tactics', async () => {
    const calls = fixtures(Object.fromEntries(Array.from({ length: 8 }, (_, i) =>
      ['2025/0' + (i + 1), Array.from({ length: 15 }, (_, j) => game(i * 15 + j + 1, 'large'))])));
    let previous = 0;
    for (const limit of [20, 50, 100, 'all'] as const) {
      const current = await scan('Large', limit);
      expect(current.checked).toBe(limit === 'all' ? 120 : limit);
      expect(current.reused).toBe(previous);
      expect(current.library.profile.games).toBe(current.checked);
      previous = current.checked;
    }
    calls.length = 0;
    startEngine.mockClear();
    const again = await scan('large', 'all');
    expect(again).toMatchObject({ checked: 120, reused: 120, positions: 0, done: true });
    expect(startEngine).not.toHaveBeenCalled();
    expect(calls).toEqual(['large/archives', 'large/2025/08']);
  });

  it('saves each game before moving on, resumes across launches, and deduplicates positions', async () => {
    const records: ChessComGame[] = [{ ...game(1, 'mate'), pgn: missedMate }, { ...game(2, 'mate'), pgn: missedMate }];
    fixtures({ '2025/02': records });
    const controller = new AbortController();
    await expect(generate('Mate', 'all', controller.signal, current => {
      if (current.checked === 1) controller.abort();
    })).rejects.toMatchObject({ name: 'AbortError' });
    const saved = await Library.load('mate');
    expect(saved.profile).toMatchObject({ finished: false, puzzles: 1, games: 1, limit: 'all' });
    expect(saved.pack().puzzles[0]).toMatchObject({ gameId: '2', color: 'white', solution: ['h5f7'] });
    const resumed = await scan('MATE', 'all');
    expect(resumed).toMatchObject({ reused: 1, checked: 2, done: true });
    expect(resumed.library.profile).toMatchObject({ finished: true, puzzles: 1, games: 2 });
    records.push(game(3, 'mate'));
    const updated = await scan('mate');
    expect(updated).toMatchObject({ checked: 3, reused: 2 });
    const offline = vi.fn();
    vi.stubGlobal('fetch', offline);
    expect((await Library.load('mate')).pack().puzzles).toHaveLength(1);
    expect((await Library.load('another')).pack().puzzles).toHaveLength(0);
    expect(offline).not.toHaveBeenCalled();
  });

  it('migrates older sets once and keeps the full library beyond one playable deck', async () => {
    const puzzles = Array.from({ length: playableSize + 2 }, (_, i) =>
      ({ gameId: 'game' + i, fen: 'position' + i, color: 'black', result: 'draw' } as Puzzle));
    const legacy = { username: 'legacy', puzzles };
    await Library.players(legacy);
    await Library.players(legacy);
    const saved = await Library.load('LEGACY');
    expect(saved.profile.puzzles).toBe(puzzles.length);
    expect(saved.ids.size).toBe(puzzles.length);
    expect(saved.pack().puzzles).toHaveLength(playableSize);
    expect((await Library.players()).filter(p => p.user === 'legacy')).toHaveLength(1);
  });

  it('stops before a request on invalid names, invalid limits, or cancellation', async () => {
    const fetch = vi.fn();
    vi.stubGlobal('fetch', fetch);
    await expect(scan('../sample')).rejects.toThrow(/username/);
    await expect(scan('sample', 0 as Limit)).rejects.toThrow(/how many/);
    await expect(generate('sample', 20, AbortSignal.abort(), () => {})).rejects.toMatchObject({ name: 'AbortError' });
    expect(fetch).not.toHaveBeenCalled();
  });

  it('reports missing players, rate limits and empty archives', async () => {
    vi.stubGlobal('fetch', vi.fn()
      .mockResolvedValueOnce(new Response(null, { status: 404 }))
      .mockResolvedValueOnce(new Response(null, { status: 429 }))
      .mockResolvedValueOnce(Response.json({ archives: [] })));
    await expect(scan('sample')).rejects.toThrow(/not found/);
    await expect(scan('sample')).rejects.toThrow(/busy/);
    await expect(scan('sample')).rejects.toThrow(/No finished/);
  });

  it('keeps completed games if an older archive fails, even when the scan was expanded', async () => {
    const newest = Array.from({ length: 20 }, (_, i) => game(i + 1, 'interrupted'));
    fixtures({ '2025/03': newest });
    await scan('interrupted', 20);
    vi.stubGlobal('fetch', vi.fn()
      .mockResolvedValueOnce(Response.json({ archives: ['/2025/02', '/2025/03'] }))
      .mockResolvedValueOnce(Response.json({ games: newest }))
      .mockResolvedValueOnce(new Response(null, { status: 429 })));
    await expect(scan('interrupted', 50)).rejects.toThrow(/busy/);
    expect((await Library.load('interrupted')).profile).toMatchObject({ limit: 50, games: 20, finished: false });
    fixtures({ '2025/02': [game(21, 'interrupted')], '2025/03': newest });
    expect(await scan('interrupted', 50)).toMatchObject({ reused: 20, checked: 21, done: true });
  });

  it('terminates pending Stockfish work when the dialog is dismissed', async () => {
    fixtures({ '2025/01': [game(1)] });
    const controller = new AbortController();
    const terminate = vi.fn();
    vi.stubGlobal('Worker', class {
      postMessage() { queueMicrotask(() => controller.abort()); }
      terminate = terminate;
    });
    await expect(generate('sample', 20, controller.signal, () => {})).rejects.toThrow();
    expect(terminate).toHaveBeenCalled();
    expect((await Library.load('sample')).ids.size).toBe(0);
  });
});
