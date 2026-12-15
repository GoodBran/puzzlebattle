import type { Color } from 'chessops';

/** A score from the side to move's point of view. Exactly one of cp or mate is set. */
export interface Score {
  cp?: number;
  /** Moves to mate. Positive: the side to move mates. Negative: it gets mated. 0: it is mated now. */
  mate?: number;
}

export interface EngineLine {
  /** UCI moves, first one is the move being scored. */
  pv: string[];
  score: Score;
  depth: number;
}

export type PlayerResult = 'win' | 'loss' | 'draw';

export interface PlayedMove {
  ply: number;
  /** FEN before the move. */
  fen: string;
  uci: string;
  san: string;
  /** Seconds left on the mover's clock after the move, when the PGN has %clk. */
  clock?: number;
}

export interface GameRecord {
  id: string;
  url: string;
  endTime: number;
  timeClass: string;
  timeControl: string;
  /** Starting seconds, or undefined for daily games. */
  baseSeconds?: number;
  rated: boolean;
  color: Color;
  playerRating: number;
  opponent: string;
  opponentRating: number;
  result: PlayerResult;
  eco?: string;
  /** Full opening name, from the ECOUrl header. */
  opening?: string;
  /** Short family name used for bosses, such as "Italian Game". */
  openingFamily?: string;
  moves: PlayedMove[];
  /** FEN after the last move. */
  finalFen: string;
}

export type Motif =
  | 'backRankMate'
  | 'smotheredMate'
  | 'mate'
  | 'fork'
  | 'pin'
  | 'discoveredAttack'
  | 'hangingPiece'
  | 'defense'
  | 'advantage';

export type MonsterId =
  | 'backRankSpecter'
  | 'matingWraith'
  | 'forkSpider'
  | 'pinSerpent'
  | 'discoveryMimic'
  | 'loosePieceGoblin'
  | 'panicImp'
  | 'hourglassGolem'
  | 'shadowOoze';

export type PuzzleKind = 'mate' | 'attack' | 'defense';

export interface Puzzle {
  id: string;
  gameId: string;
  gameUrl: string;
  playedAt: string;
  timeClass: string;
  color: Color;
  opponent: string;
  playerRating: number;
  opponentRating: number;
  result: PlayerResult;
  opening?: string;
  openingFamily?: string;
  ply: number;
  /** Full move number, as shown in the game (23 for 23. Re8). */
  moveNumber: number;
  /** Position the player faces. The player is to move. */
  fen: string;
  /** The opponent's move that led to this position, for highlighting. */
  lastMove?: string;
  played: { uci: string; san: string };
  /** Alternating moves, starting and ending with the player's move. */
  solution: string[];
  solutionSan: string[];
  /** Other moves that also count as correct for the first move (two mates in one, for example). */
  alsoAccepted: string[];
  /** Each other correct first move => its whole line (first move, reply, ...). */
  alternatives: Record<string, string[]>;
  kind: PuzzleKind;
  mateIn?: number;
  motifs: Motif[];
  monster: MonsterId;
  /** Player's chance of winning with best play, 0 to 1. */
  winBefore: number;
  /** Player's chance of winning after the move actually played. */
  winAfter: number;
  /** Seconds on the clock when the move was played. */
  clock?: number;
  timeTrouble: boolean;
}

export interface MonsterSummary {
  id: MonsterId;
  name: string;
  puzzles: number;
  games: number;
  lastSeen?: string;
}

export type BossStatus = 'awake' | 'forming';

export interface BossSummary {
  name: string;
  openingFamily: string;
  color: Color;
  games: number;
  losses: number;
  lossRate: number;
  status: BossStatus;
  puzzleIds: string[];
}

export interface MineOutput {
  version: 1;
  username: string;
  generatedAt: string;
  settings: Record<string, unknown>;
  stats: {
    gamesRead: number;
    positionsScanned: number;
    candidates: number;
    puzzles: number;
    multiAnswer: number;
    rejected: Record<string, number>;
    seconds: number;
  };
  puzzles: Puzzle[];
  monsters: MonsterSummary[];
  bosses: BossSummary[];
}
