import { afterEach, describe, expect, it, vi } from 'vitest';
import { generate, recentGames } from '../src/browser.ts';

const game = {
  rules: 'chess', time_class: 'rapid', time_control: '600', end_time: 10, rated: true,
  url: 'https://www.chess.com/game/live/one', pgn: '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 1-0',
  white: { username: 'Sample', rating: 1500, result: 'win' },
  black: { username: 'Knight_1', rating: 1460, result: 'resigned' },
};
const signal = () => new AbortController().signal;
afterEach(() => vi.unstubAllGlobals());

describe('browser puzzle import', () => {
  it('uses the player’s side and takes at most 20 newest eligible games, one month at a time', async () => {
    const fetch = vi.fn()
      .mockResolvedValueOnce(Response.json({ archives: ['/2025/01', '/2025/02', '/2025/03'] }))
      .mockResolvedValueOnce(Response.json({ games: [
        game, { ...game, rules: 'chess960' }, { ...game, pgn: '' }, { ...game, end_time: 0 },
        { ...game, black: game.white }, { ...game, pgn: '[SetUp "1"]\n\n' + game.pgn },
      ] }))
      .mockResolvedValueOnce(Response.json({ games: Array.from({ length: 30 }, (_, i) => ({ ...game, end_time: i + 1 })) }));
    vi.stubGlobal('fetch', fetch);
    const records = await recentGames('KNIGHT_1', signal());
    expect(records).toHaveLength(20);
    expect(records[0]).toMatchObject({ color: 'black', opponent: 'Sample', endTime: 10 });
    expect(records[1].endTime).toBe(30);
    expect(records.at(-1)?.endTime).toBe(12);
    expect(fetch.mock.calls.map(([url, options]) => [url, options.credentials, JSON.parse(options.body)])).toEqual(
      ['archives', '2025/03', '2025/02'].map(month => ['/api/games', 'omit', { username: 'knight_1', month }]),
    );
  });

  it('rejects invalid names and cancelled imports before starting a request', async () => {
    const fetch = vi.fn();
    vi.stubGlobal('fetch', fetch);
    await expect(recentGames('../sample', signal())).rejects.toThrow(/username/);
    await expect(recentGames('sample', AbortSignal.abort())).rejects.toMatchObject({ name: 'AbortError' });
    expect(fetch).not.toHaveBeenCalled();
  });

  it('reports missing players, rate limits and empty archives', async () => {
    vi.stubGlobal('fetch', vi.fn()
      .mockResolvedValueOnce(new Response(null, { status: 404 }))
      .mockResolvedValueOnce(new Response(null, { status: 429 }))
      .mockResolvedValueOnce(Response.json({ archives: [] })));
    await expect(recentGames('sample', signal())).rejects.toThrow(/not found/);
    await expect(recentGames('sample', signal())).rejects.toThrow(/busy/);
    await expect(recentGames('sample', signal())).rejects.toThrow(/No finished/);
  });

  it('terminates pending Stockfish work when the dialog is dismissed', async () => {
    vi.stubGlobal('fetch', vi.fn()
      .mockResolvedValueOnce(Response.json({ archives: ['/2025/01'] }))
      .mockResolvedValueOnce(Response.json({ games: [game] })));
    const controller = new AbortController();
    const terminate = vi.fn();
    vi.stubGlobal('Worker', class {
      postMessage() { queueMicrotask(() => controller.abort()); }
      terminate = terminate;
    });
    await expect(generate('sample', controller.signal, () => {})).rejects.toThrow();
    expect(terminate).toHaveBeenCalled();
  });
});
