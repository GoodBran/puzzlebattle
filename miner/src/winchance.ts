import type { Score } from './types.ts';

/** Same curve Lichess uses to turn centipawns into a chance of winning. */
const K = 0.00368208;

/** Chance of winning, 0 to 1, for the side to move. */
export function winChance(score: Score): number {
  if (score.mate !== undefined) return score.mate > 0 ? 1 : 0;
  const cp = Math.max(-1500, Math.min(1500, score.cp ?? 0));
  return 1 / (1 + Math.exp(-K * cp));
}

/** The same score seen by the other side. */
export function flip(score: Score): Score {
  if (score.mate !== undefined) return { mate: -score.mate };
  return { cp: -(score.cp ?? 0) };
}

export function formatScore(score: Score): string {
  if (score.mate !== undefined) return `#${score.mate}`;
  const cp = score.cp ?? 0;
  return (cp >= 0 ? '+' : '') + (cp / 100).toFixed(2);
}
