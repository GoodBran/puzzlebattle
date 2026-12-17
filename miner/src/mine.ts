import { makeFen } from 'chessops/fen';
import { makeSanAndPlay } from 'chessops/san';
import { parseUci } from 'chessops/util';
import type { EnginePool } from './engine.ts';
import { monsterFor, positionFromFen, tagPuzzle } from './tag.ts';
import type { EngineLine, GameRecord, Puzzle, PuzzleKind, Score } from './types.ts';
import { winChance } from './winchance.ts';

type Analysis = Pick<EnginePool, 'analyse'>;

export interface MineSettings {
  /** Depth for the quick pass over every position. */
  scanDepth: number;
  /** Depth for checking candidates and building solutions. */
  verifyDepth: number;
  /** How much the player's chance of winning must fall, 0 to 1, to count as a mistake. */
  minDrop: number;
  /** Below this chance of winning the position was already lost, so there is nothing to find. */
  minWinBefore: number;
  /** How much better, 0 to 1, the best move must be than the second best. */
  uniqueGap: number;
  /** Longest mate kept as a puzzle, in the player's moves. */
  maxMate: number;
  /** Longest non-mating solution, in the player's moves. */
  maxPlayerMoves: number;
  /** Most first moves that may all count as correct (each gets its own line). */
  maxAnswers: number;
}

export const DEFAULT_SETTINGS: MineSettings = {
  scanDepth: 12,
  verifyDepth: 18,
  minDrop: 0.2,
  minWinBefore: 0.35,
  uniqueGap: 0.2,
  maxMate: 4,
  maxPlayerMoves: 3,
  maxAnswers: 3,
};

export interface MineStats {
  positionsScanned: number;
  candidates: number;
  /** Puzzles kept with more than one correct first move. */
  multiAnswer: number;
  rejected: Record<string, number>;
}

function reject(stats: MineStats, reason: string): null {
  stats.rejected[reason] = (stats.rejected[reason] ?? 0) + 1;
  return null;
}

/**
 * Which first moves count as correct? The engine's best, plus any other move about as good:
 * with a mate on the board only other mates, otherwise any move within `uniqueGap` of the best.
 * `lines` comes from MultiPV `maxAnswers + 1`; null when every line counts, as there may be more
 * answers than we looked at, or when the best line is missing.
 */
export function answers(lines: EngineLine[], uniqueGap: number, maxAnswers: number): { also: string[] } | null {
  const [best, ...rest] = lines;
  if (!best) return null;
  const bm = best.score.mate;
  const good =
    bm !== undefined && bm > 0
      ? rest.filter((l) => l.score.mate !== undefined && l.score.mate > 0)
      : rest.filter((l) => winChance(l.score) >= winChance(best.score) - uniqueGap);
  if (good.length + 1 > maxAnswers || (good.length > 0 && good.length === rest.length && rest.length >= maxAnswers))
    return null;
  return { also: good.map((l) => l.pv[0]) };
}

/** The strict form, for moves after the first: one clear answer, or null. */
export function onlyMove(lines: EngineLine[], uniqueGap: number): { also: string[] } | null {
  const only = answers(lines, uniqueGap, 1);
  if (only) return only;
  // Several mates in one are all fine: any mate counts on the last move.
  const [best] = lines;
  if (best?.score.mate === 1 && lines.every((l) => l.score.mate === 1 || !(l.score.mate! > 0))) {
    return { also: lines.slice(1).filter((l) => l.score.mate === 1).map((l) => l.pv[0]) };
  }
  return null;
}

function isTactical(fen: string, uci: string): boolean {
  const pos = positionFromFen(fen);
  const move = parseUci(uci);
  if (!move || !('from' in move)) return false;
  if (pos.board.get(move.to)) return true;
  if (move.promotion) return true;
  const after = pos.clone();
  after.play(move);
  return after.isCheck();
}

function fenAfter(fen: string, uci: string): string {
  const pos = positionFromFen(fen);
  pos.play(parseUci(uci)!);
  return makeFen(pos.toSetup());
}

/** Chance of winning for the player after their move, from the evaluation of the next position. */
function winAfter(nextFen: string, nextScore: Score | undefined): number {
  const pos = positionFromFen(nextFen);
  if (pos.isCheckmate()) return 1;
  if (pos.isEnd()) return 0.5;
  return nextScore ? 1 - winChance(nextScore) : 0.5;
}

/**
 * The solution starting with `first`: the player's moves and the replies, while each next move
 * stays the only good one (a mate must be forced to the end). A string names why it failed.
 */
async function buildLine(
  pool: Analysis,
  s: MineSettings,
  startFen: string,
  first: string,
  kind: PuzzleKind,
  mateIn: number | undefined,
): Promise<string[] | string> {
  const solution = [first];
  let fen = fenAfter(startFen, first);
  const playerMoves = mateIn ?? s.maxPlayerMoves;
  for (let n = 1; n < playerMoves; n++) {
    if (positionFromFen(fen).isEnd()) break;
    const [reply] = await pool.analyse(fen, { depth: s.verifyDepth, multipv: 1 });
    if (!reply) break;
    const replyFen = fenAfter(fen, reply.pv[0]);
    if (positionFromFen(replyFen).isEnd()) break;
    const next = await pool.analyse(replyFen, { depth: s.verifyDepth, multipv: 2 });
    const nextOnly = onlyMove(next, s.uniqueGap);
    if (!nextOnly || !next[0]) {
      if (kind === 'mate') return 'mateNotUnique';
      break;
    }
    if (kind !== 'mate' && !isTactical(replyFen, next[0].pv[0])) break;
    solution.push(reply.pv[0], next[0].pv[0]);
    fen = fenAfter(replyFen, next[0].pv[0]);
  }
  if (kind === 'mate' && !positionFromFen(fen).isCheckmate()) return 'mateNotReached';
  return solution;
}

export async function mineGame(game: GameRecord, pool: Analysis, s: MineSettings, stats: MineStats): Promise<Puzzle[]> {
  const fens = [...game.moves.map((m) => m.fen), game.finalFen];
  const mine = game.moves.filter((m) => (m.ply % 2 === 0) === (game.color === 'white'));

  // Pass 1: a quick look at every position the player faced and every position they left.
  const needed = new Set<number>();
  for (const m of mine) {
    needed.add(m.ply);
    needed.add(m.ply + 1);
  }
  const scan = new Map<number, EngineLine>();
  await Promise.all(
    [...needed].map(async (i) => {
      if (positionFromFen(fens[i]).isEnd()) return;
      const [line] = await pool.analyse(fens[i], { depth: s.scanDepth, multipv: 1 });
      if (line) scan.set(i, line);
    }),
  );
  stats.positionsScanned += needed.size;

  const candidates = mine.filter((m) => {
    const best = scan.get(m.ply);
    if (!best || best.pv[0] === m.uci) return false;
    const before = winChance(best.score);
    const after = winAfter(fens[m.ply + 1], scan.get(m.ply + 1)?.score);
    const missedMate = best.score.mate !== undefined && best.score.mate > 0 && best.score.mate <= s.maxMate && after < 1;
    return (before - after >= s.minDrop && before >= s.minWinBefore) || missedMate;
  });
  stats.candidates += candidates.length;

  // Pass 2: look deeper, keep only positions with one clear answer, and build the solution.
  const puzzles = await Promise.all(
    candidates.map(async (m): Promise<Puzzle | null> => {
      const pos = positionFromFen(m.fen);
      let legal = 0;
      for (const [, dests] of pos.allDests()) legal += dests.size();
      if (legal <= 1) return reject(stats, 'forced');

      const lines = await pool.analyse(m.fen, { depth: s.verifyDepth, multipv: s.maxAnswers + 1 });
      const best = lines[0];
      if (!best) return reject(stats, 'noEval');
      const only = answers(lines, s.uniqueGap, s.maxAnswers);
      if (!only) return reject(stats, 'notUnique');
      if (best.pv[0] === m.uci || only.also.includes(m.uci)) return reject(stats, 'playedBest');

      const before = winChance(best.score);
      const after = winAfter(fens[m.ply + 1], scan.get(m.ply + 1)?.score);
      const mateIn = best.score.mate !== undefined && best.score.mate > 0 ? best.score.mate : undefined;
      if (mateIn !== undefined && mateIn > s.maxMate) return reject(stats, 'longMate');
      if (mateIn === undefined && before - after < s.minDrop) return reject(stats, 'smallDrop');
      let kind: PuzzleKind = mateIn !== undefined ? 'mate' : before >= 0.6 ? 'attack' : 'defense';

      const built = await buildLine(pool, s, m.fen, best.pv[0], kind, mateIn);
      if (typeof built === 'string') return reject(stats, built);
      const solution = built;

      // Every other move that counts gets its own line, so the game can play on after it.
      const alternatives: Record<string, string[]> = {};
      for (const alt of only.also) {
        const altLine = lines.find((l) => l.pv[0] === alt);
        const altMate = altLine?.score.mate !== undefined && altLine.score.mate > 0 ? altLine.score.mate : undefined;
        if (altMate !== undefined && altMate > s.maxMate) return reject(stats, 'altLongMate');
        const altBuilt = await buildLine(pool, s, m.fen, alt, altMate !== undefined ? 'mate' : kind, altMate);
        if (typeof altBuilt === 'string') return reject(stats, 'altFailed');
        alternatives[alt] = altBuilt;
      }
      if (only.also.length) stats.multiAnswer += 1;

      // A quiet one-move answer is only fair when the move you played walked into a tactic:
      // then the puzzle is "spot the danger". Otherwise it is engine taste, not a puzzle.
      if (kind !== 'mate' && solution.length === 1 && !isTactical(m.fen, solution[0])) {
        const punish = scan.get(m.ply + 1)?.pv[0];
        if (!punish || !isTactical(fens[m.ply + 1], punish)) return reject(stats, 'quiet');
        kind = 'defense';
      }

      const sanPos = positionFromFen(m.fen);
      const solutionSan = solution.map((u) => makeSanAndPlay(sanPos, parseUci(u)!));
      const motifs = tagPuzzle(m.fen, solution, kind);
      const prevOwn = game.moves[m.ply - 2];
      const clock = prevOwn?.clock ?? game.baseSeconds;
      const timeTrouble = clock !== undefined && game.baseSeconds !== undefined && clock < Math.max(20, game.baseSeconds * 0.1);

      return {
        id: `${game.id}-${m.ply}`,
        gameId: game.id,
        gameUrl: game.url,
        playedAt: new Date(game.endTime * 1000).toISOString(),
        timeClass: game.timeClass,
        color: game.color,
        opponent: game.opponent,
        playerRating: game.playerRating,
        opponentRating: game.opponentRating,
        result: game.result,
        opening: game.opening,
        openingFamily: game.openingFamily,
        ply: m.ply,
        moveNumber: Math.floor(m.ply / 2) + 1,
        fen: m.fen,
        lastMove: game.moves[m.ply - 1]?.uci,
        played: { uci: m.uci, san: m.san },
        solution,
        solutionSan,
        alsoAccepted: only.also,
        alternatives,
        kind,
        mateIn,
        motifs,
        monster: monsterFor(motifs, timeTrouble),
        winBefore: round(before),
        winAfter: round(after),
        clock,
        timeTrouble,
      };
    }),
  );
  return dropRepeats(puzzles.filter((p): p is Puzzle => p !== null), stats);
}

/**
 * The same missed idea often stays on the board for several moves (you can play ...Nb4 on
 * moves 7, 8 and 9). Keep the first time it appears and drop the rest.
 */
export function dropRepeats(puzzles: Puzzle[], stats: MineStats): Puzzle[] {
  const kept: Puzzle[] = [];
  for (const p of puzzles.toSorted((a, b) => a.ply - b.ply)) {
    const repeat = kept.some((k) => k.gameId === p.gameId && k.solution[0] === p.solution[0] && p.ply - k.ply <= 12);
    if (repeat) reject(stats, 'repeat');
    else kept.push(p);
  }
  return kept;
}

function round(x: number): number {
  return Math.round(x * 1000) / 1000;
}
