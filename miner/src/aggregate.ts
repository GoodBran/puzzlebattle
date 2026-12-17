import { MONSTER_NAMES } from './tag.ts';
import type { BossSummary, GameRecord, MonsterId, MonsterSummary, Puzzle } from './types.ts';

export function summariseMonsters(puzzles: Puzzle[]): MonsterSummary[] {
  const by = new Map<MonsterId, Puzzle[]>();
  for (const p of puzzles) by.set(p.monster, [...(by.get(p.monster) ?? []), p]);
  return [...by.entries()]
    .map(([id, ps]) => ({
      id,
      name: MONSTER_NAMES[id],
      puzzles: ps.length,
      games: new Set(ps.map((p) => p.gameId)).size,
      lastSeen: ps.map((p) => p.playedAt).sort().at(-1),
    }))
    .sort((a, b) => b.puzzles - a.puzzles);
}

/** Losses it takes for an opening to become a boss, and to start forming one. */
export const BOSS_AWAKE = 8;
export const BOSS_FORMING = 4;

const BOSS_TITLES = ['Lich', 'Wyrm', 'Golem', 'Hydra', 'Warden', 'Revenant'];

function bossName(family: string, index: number): string {
  return `The ${family.replace(/ (Game|Opening|Defense|System)$/, '')} ${BOSS_TITLES[index % BOSS_TITLES.length]}`;
}

export type BossGame = Pick<GameRecord, 'id' | 'color' | 'result' | 'openingFamily'>;

/** Openings the player keeps losing, per colour. */
export function summariseBosses(games: BossGame[], puzzles: Puzzle[]): BossSummary[] {
  const groups = new Map<string, BossGame[]>();
  for (const g of games) {
    if (!g.openingFamily) continue;
    const key = `${g.color}|${g.openingFamily}`;
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key)!.push(g);
  }
  const bosses: BossSummary[] = [];
  for (const [key, gs] of groups) {
    const [color, family] = key.split('|') as [GameRecord['color'], string];
    const losses = gs.filter((g) => g.result === 'loss').length;
    if (losses < BOSS_FORMING) continue;
    const ids = new Set(gs.map((g) => g.id));
    bosses.push({
      name: '',
      openingFamily: family,
      color,
      games: gs.length,
      losses,
      lossRate: Math.round((losses / gs.length) * 100) / 100,
      status: losses >= BOSS_AWAKE ? 'awake' : 'forming',
      // Opening mistakes only: the first 15 moves.
      puzzleIds: puzzles.filter((p) => ids.has(p.gameId) && p.moveNumber <= 15).map((p) => p.id),
    });
  }
  bosses.sort((a, b) => b.losses - a.losses);
  bosses.forEach((b, i) => (b.name = bossName(b.openingFamily, i)));
  return bosses;
}
