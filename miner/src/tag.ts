import { Chess } from 'chessops/chess';
import { attacks, between, ray } from 'chessops/attacks';
import { parseFen } from 'chessops/fen';
import { opposite, parseUci, squareRank } from 'chessops/util';
import type { Color, NormalMove, Role, Square } from 'chessops';
import type { MonsterId, Motif, PuzzleKind } from './types.ts';

export const VALUE: Record<Role, number> = { pawn: 1, knight: 3, bishop: 3, rook: 5, queen: 9, king: 100 };

export function positionFromFen(fen: string): Chess {
  return Chess.fromSetup(parseFen(fen).unwrap()).unwrap();
}

function isDefended(pos: Chess, square: Square, by: Color): boolean {
  return pos.kingAttackers(square, by, pos.board.occupied).nonEmpty();
}

/** Opponent pieces the piece on `from` attacks that are worth attacking: the king, anything bigger, or anything loose. */
function targetsOf(pos: Chess, from: Square): Square[] {
  const piece = pos.board.get(from);
  if (!piece) return [];
  const enemy = opposite(piece.color);
  const out: Square[] = [];
  for (const sq of attacks(piece, from, pos.board.occupied).intersect(pos.board[enemy])) {
    const target = pos.board.get(sq)!;
    if (target.role === 'king' || VALUE[target.role] > VALUE[piece.role] || !isDefended(pos, sq, enemy)) out.push(sq);
  }
  return out;
}

function backRank(color: Color): number {
  return color === 'white' ? 0 : 7;
}

/** Tags a mating line by how the mate looks at the end. */
function mateMotif(final: Chess, lastMove: NormalMove): Motif {
  const mated = final.turn;
  const king = final.board.kingOf(mated);
  const mater = final.board.get(lastMove.to);
  if (king === undefined || !mater) return 'mate';
  if (mater.role === 'knight') {
    const around = attacks({ role: 'king', color: mated }, king, final.board.occupied);
    if (around.diff(final.board[mated]).isEmpty()) return 'smotheredMate';
  }
  if ((mater.role === 'rook' || mater.role === 'queen') && squareRank(king) === backRank(mated) && squareRank(lastMove.to) === backRank(mated)) {
    return 'backRankMate';
  }
  return 'mate';
}

/** Tactical motifs of one move, from the position it is played in. Mates are tagged separately. */
function moveMotifs(pos: Chess, move: NormalMove): Motif[] {
  const motifs: Motif[] = [];
  const me = pos.turn;
  const enemy = opposite(me);
  const mover = pos.board.get(move.from);
  if (!mover) return motifs;
  const captured = pos.board.get(move.to);
  const capturedLoose = captured ? !isDefended(pos, move.to, enemy) || VALUE[captured.role] > VALUE[mover.role] : false;

  // Sliders other than the mover, and what they hit before the move, to spot discovered attacks.
  const sliderTargetsBefore = new Map<Square, Set<Square>>();
  for (const sq of pos.board[me].intersect(pos.board.bishop.union(pos.board.rook).union(pos.board.queen))) {
    if (sq !== move.from) sliderTargetsBefore.set(sq, new Set(targetsOf(pos, sq)));
  }

  const after = pos.clone();
  after.play(move);

  // Fork: the moved piece now hits two worthwhile targets (pawns don't count).
  const hits = targetsOf(after, move.to).filter((sq) => after.board.get(sq)!.role !== 'pawn');
  if (hits.length >= 2) motifs.push('fork');

  // Pin: the moved piece pins an enemy piece to its king or queen.
  const moved = after.board.get(move.to);
  if (moved && ['bishop', 'rook', 'queen'].includes(moved.role)) {
    const anchors = [after.board.kingOf(enemy), ...after.board.pieces(enemy, 'queen')].filter((s): s is Square => s !== undefined);
    for (const anchor of anchors) {
      if (ray(move.to, anchor).isEmpty()) continue;
      const inBetween = between(move.to, anchor).intersect(after.board.occupied);
      if (inBetween.size() !== 1) continue;
      const pinnedSq = inBetween.first()!;
      const pinned = after.board.get(pinnedSq)!;
      if (pinned.color !== enemy || pinned.role === 'king') continue;
      if (!attacks(moved, move.to, after.board.occupied.without(pinnedSq)).has(anchor)) continue;
      if (VALUE[pinned.role] < VALUE[after.board.get(anchor)!.role]) {
        motifs.push('pin');
        break;
      }
    }
  }

  // Discovered attack: another slider now hits something new that isn't a pawn.
  for (const [sq, before] of sliderTargetsBefore) {
    if (!after.board.get(sq)) continue;
    const now = targetsOf(after, sq).filter((t) => !before.has(t));
    if (now.some((t) => after.board.get(t)!.role !== 'pawn')) {
      motifs.push('discoveredAttack');
      break;
    }
  }

  if (captured && capturedLoose) motifs.push('hangingPiece');
  return motifs;
}

/**
 * Motifs of a solution, from the position the player faces. Every one of the player's
 * moves is looked at, so a quiet first move that sets up a fork is still a fork.
 * `line` is the whole solution in UCI, `kind` comes from the engine verdict.
 */
export function tagPuzzle(fen: string, line: string[], kind: PuzzleKind): Motif[] {
  const motifs: Motif[] = [];
  const pos = positionFromFen(fen);
  const moves = line.map((u) => parseUci(u) as NormalMove | undefined);
  if (moves.some((m) => !m || !('from' in m))) return ['advantage'];

  if (kind === 'mate') {
    const final = pos.clone();
    for (const m of moves) final.play(m!);
    motifs.push(final.isCheckmate() ? mateMotif(final, moves.at(-1)!) : 'mate');
  } else {
    const walk = pos.clone();
    moves.forEach((m, i) => {
      if (i % 2 === 0) motifs.push(...moveMotifs(walk, m!));
      walk.play(m!);
    });
    if (kind === 'defense') motifs.push('defense');
  }

  if (motifs.length === 0) motifs.push('advantage');
  return [...new Set(motifs)];
}

const MONSTER_FOR: [Motif, MonsterId][] = [
  ['backRankMate', 'backRankSpecter'],
  ['smotheredMate', 'matingWraith'],
  ['mate', 'matingWraith'],
  ['fork', 'forkSpider'],
  ['pin', 'pinSerpent'],
  ['discoveredAttack', 'discoveryMimic'],
  ['hangingPiece', 'loosePieceGoblin'],
  ['defense', 'panicImp'],
];

/** The one monster a puzzle feeds. Time trouble only claims puzzles with no clearer motif. */
export function monsterFor(motifs: Motif[], timeTrouble: boolean): MonsterId {
  for (const [motif, monster] of MONSTER_FOR) if (motifs.includes(motif)) return monster;
  return timeTrouble ? 'hourglassGolem' : 'shadowOoze';
}

export const MONSTER_NAMES: Record<MonsterId, string> = {
  backRankSpecter: 'Back-Rank Specter',
  matingWraith: 'Mating Wraith',
  forkSpider: 'Fork Spider',
  pinSerpent: 'Pin Serpent',
  discoveryMimic: 'Discovery Mimic',
  loosePieceGoblin: 'Loose-Piece Goblin',
  panicImp: 'Panic Imp',
  hourglassGolem: 'Hourglass Golem',
  shadowOoze: 'Shadow Ooze',
};
