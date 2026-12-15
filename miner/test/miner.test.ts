import { describe, expect, it } from 'vitest';
import { summariseBosses } from '../src/aggregate.ts';
import { parseInfo } from '../src/engine.ts';
import { openingFamily, openingFromEcoUrl, toGameRecord } from '../src/games.ts';
import { answers, onlyMove } from '../src/mine.ts';
import { monsterFor, tagPuzzle } from '../src/tag.ts';
import type { EngineLine, GameRecord } from '../src/types.ts';
import { winChance } from '../src/winchance.ts';

const line = (pv: string, score: EngineLine['score']): EngineLine => ({ pv: [pv], score, depth: 18 });

describe('winChance', () => {
  it('is even at 0 and certain with a mate', () => {
    expect(winChance({ cp: 0 })).toBeCloseTo(0.5);
    expect(winChance({ mate: 3 })).toBe(1);
    expect(winChance({ mate: -2 })).toBe(0);
    expect(winChance({ cp: 300 })).toBeGreaterThan(0.7);
  });
});

describe('onlyMove', () => {
  it('keeps a move that is much better than the next', () => {
    expect(onlyMove([line('e1e8', { cp: 600 }), line('h2h3', { cp: 20 })], 0.2)).toEqual({ also: [] });
  });
  it('rejects two moves that are about as good', () => {
    expect(onlyMove([line('e1e8', { cp: 250 }), line('h2h3', { cp: 200 })], 0.2)).toBeNull();
  });
  it('accepts every mate in one, but rejects two longer mates', () => {
    expect(onlyMove([line('a', { mate: 1 }), line('b', { mate: 1 })], 0.2)).toEqual({ also: ['b'] });
    expect(onlyMove([line('a', { mate: 2 }), line('b', { mate: 3 })], 0.2)).toBeNull();
    expect(onlyMove([line('a', { mate: 2 }), line('b', { cp: 400 })], 0.2)).toEqual({ also: [] });
  });
});

describe('answers', () => {
  it('keeps every move about as good as the best, up to the limit', () => {
    expect(answers([line('a', { cp: 600 }), line('b', { cp: 20 })], 0.2, 3)).toEqual({ also: [] });
    expect(answers([line('a', { cp: 600 }), line('b', { cp: 550 }), line('c', { cp: 0 })], 0.2, 3)).toEqual({ also: ['b'] });
  });
  it('rejects when more moves are good than allowed', () => {
    const lines = ['a', 'b', 'c', 'd'].map((m) => line(m, { cp: 500 }));
    expect(answers(lines, 0.2, 3)).toBeNull();
  });
  it('counts only other mates as answers when there is a mate', () => {
    expect(answers([line('a', { mate: 2 }), line('b', { mate: 3 }), line('c', { cp: 900 })], 0.2, 3)).toEqual({ also: ['b'] });
  });
});

describe('parseInfo', () => {
  it('reads multipv, score and pv', () => {
    const r = parseInfo('info depth 18 seldepth 25 multipv 2 score cp -35 nodes 1000 nps 1 pv e7e5 g1f3');
    expect(r).toEqual({ multipv: 2, line: { depth: 18, score: { cp: -35 }, pv: ['e7e5', 'g1f3'] } });
    expect(parseInfo('info depth 5 score mate 3 pv d1h5')?.line.score).toEqual({ mate: 3 });
    expect(parseInfo('info depth 5 score cp 10 lowerbound pv d1h5')).toBeNull();
  });
});

describe('tagPuzzle', () => {
  it('finds a back-rank mate', () => {
    const m = tagPuzzle('6k1/1b3ppp/2n5/8/7q/2N5/PPP2PPP/4R1K1 w - - 0 1', ['e1e8'], 'mate');
    expect(m).toContain('backRankMate');
    expect(monsterFor(m, false)).toBe('backRankSpecter');
  });
  it('finds a smothered mate', () => {
    expect(tagPuzzle('6rk/6pp/8/6N1/8/8/8/6K1 w - - 0 1', ['g5f7'], 'mate')).toContain('smotheredMate');
  });
  it('calls Qxf7# a plain mate', () => {
    expect(tagPuzzle('r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5Q2/PPPP1PPP/RNB1K1NR w KQkq - 0 1', ['f3f7'], 'mate')).toEqual(['mate']);
  });
  it('finds a knight fork of king and rook', () => {
    const m = tagPuzzle('r3k2r/ppp2ppp/8/3N4/8/8/PPP2PPP/R3K2R w KQkq - 0 1', ['d5c7'], 'attack');
    expect(m).toContain('fork');
    expect(monsterFor(m, false)).toBe('forkSpider');
  });
  it('finds a pin to the king', () => {
    expect(tagPuzzle('r1bqkbnr/ppp2ppp/2np4/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 0 1', ['f1b5'], 'attack')).toContain('pin');
  });
  it('finds a free piece', () => {
    expect(tagPuzzle('4k3/8/8/3q4/8/8/8/3RK3 w - - 0 1', ['d1d5'], 'attack')).toContain('hangingPiece');
  });
  it('finds a discovered attack', () => {
    // The knight moves off the d-file with check, and the rook on d1 now hits the queen on d8.
    const m = tagPuzzle('3qk3/8/8/8/8/8/3N4/3RK3 w - - 0 1', ['d2f3'], 'attack');
    expect(m).toContain('discoveredAttack');
  });
  it('falls back to time trouble, then to a plain advantage', () => {
    expect(monsterFor(['advantage'], true)).toBe('hourglassGolem');
    expect(monsterFor(['advantage'], false)).toBe('shadowOoze');
  });
});

describe('openings', () => {
  it('reads the opening name from the ECO link', () => {
    expect(openingFromEcoUrl('https://www.chess.com/openings/Italian-Game-Two-Knights-Defense-4.Ng5')).toBe('Italian Game Two Knights Defense');
    expect(openingFamily('Italian Game Two Knights Defense')).toBe('Italian Game');
    expect(openingFamily('Caro Kann Defense Advance Variation')).toBe('Caro Kann Defense');
  });
});

describe('toGameRecord', () => {
  const pgn = `[Event "Live Chess"]
[White "me"]
[Black "you"]
[ECO "C50"]
[ECOUrl "https://www.chess.com/openings/Italian-Game-3...Bc5"]

1. e4 {[%clk 0:09:58]} 1... e5 {[%clk 0:09:57]} 2. Nf3 {[%clk 0:09:50]} 2... Nc6 {[%clk 0:09:40]} 3. Bc4 {[%clk 0:09:30]} 3... Bc5 {[%clk 0:09:20]} 1-0`;
  const game = {
    url: 'https://www.chess.com/game/live/1',
    pgn,
    time_control: '600',
    time_class: 'rapid',
    end_time: 1765000000,
    rated: true,
    rules: 'chess',
    white: { username: 'Me', rating: 1500, result: 'win' },
    black: { username: 'you', rating: 1480, result: 'resigned' },
  };
  it('reads moves, clocks, colour and opening', () => {
    const g = toGameRecord(game, 'me')!;
    expect(g.color).toBe('white');
    expect(g.result).toBe('win');
    expect(g.moves.map((m) => m.san)).toEqual(['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5']);
    expect(g.moves[0].clock).toBe(598);
    expect(g.moves[0].uci).toBe('e2e4');
    expect(g.openingFamily).toBe('Italian Game');
    expect(g.baseSeconds).toBe(600);
  });
  it('sees the game from the other side', () => {
    expect(toGameRecord(game, 'you')!.result).toBe('loss');
    expect(toGameRecord(game, 'nobody')).toBeNull();
  });
});

describe('summariseBosses', () => {
  const g = (i: number, result: GameRecord['result']): GameRecord => ({
    id: `g${i}`, url: '', endTime: 0, timeClass: 'rapid', timeControl: '600', rated: true, color: 'black',
    playerRating: 1500, opponent: 'x', opponentRating: 1500, result, openingFamily: 'Italian Game', moves: [], finalFen: '',
  });
  it('wakes a boss at 8 losses and shows one forming from 4', () => {
    const eight = Array.from({ length: 10 }, (_, i) => g(i, i < 8 ? 'loss' : 'win'));
    expect(summariseBosses(eight, [])[0]).toMatchObject({ status: 'awake', losses: 8, name: 'The Italian Lich' });
    const five = Array.from({ length: 6 }, (_, i) => g(i, i < 5 ? 'loss' : 'win'));
    expect(summariseBosses(five, [])[0].status).toBe('forming');
    expect(summariseBosses(five.slice(0, 3), [])).toEqual([]);
  });
});

describe('dropRepeats', () => {
  it('keeps the first of the same missed move in one game', async () => {
    const { dropRepeats } = await import('../src/mine.ts');
    const p = (gameId: string, ply: number, first: string) => ({ gameId, ply, solution: [first] }) as unknown as import('../src/types.ts').Puzzle;
    const stats = { positionsScanned: 0, candidates: 0, multiAnswer: 0, rejected: {} as Record<string, number> };
    const kept = dropRepeats([p('a', 16, 'c6b4'), p('a', 14, 'c6b4'), p('a', 18, 'c6b4'), p('a', 20, 'e7e5'), p('b', 16, 'c6b4')], stats);
    expect(kept.map((k) => `${k.gameId}${k.ply}`)).toEqual(['a14', 'b16', 'a20']);
    expect(stats.rejected.repeat).toBe(2);
  });
});
