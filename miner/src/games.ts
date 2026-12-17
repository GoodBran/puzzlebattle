import { makeFen } from 'chessops/fen';
import { parseComment, parsePgn, startingPosition } from 'chessops/pgn';
import { makeSanAndPlay, parseSan } from 'chessops/san';
import { makeUci } from 'chessops/util';
import type { ChessComGame } from './chesscom.ts';
import type { GameRecord, PlayedMove, PlayerResult } from './types.ts';

const DRAWS = new Set(['agreed', 'repetition', 'stalemate', 'insufficient', '50move', 'timevsinsufficient']);

/** "https://www.chess.com/openings/Italian-Game-Two-Knights-Defense-4.Ng5" → "Italian Game Two Knights Defense". */
export function openingFromEcoUrl(url: string | undefined): string | undefined {
  if (!url) return undefined;
  const slug = url.split('/openings/')[1];
  if (!slug) return undefined;
  const words: string[] = [];
  for (const w of slug.split('-')) {
    if (/^\d/.test(w) || w.includes('.')) break;
    words.push(w);
  }
  return words.length ? words.join(' ') : undefined;
}

const FAMILY_END = new Set(['Game', 'Defense', 'Opening', 'Gambit', 'Attack', 'System', 'Variation']);

/** "Italian Game Two Knights Defense" → "Italian Game"; "Caro Kann Defense Advance" → "Caro Kann Defense". */
export function openingFamily(name: string | undefined): string | undefined {
  if (!name) return undefined;
  const words = name.split(' ');
  const end = words.findIndex((w) => FAMILY_END.has(w));
  return (end >= 0 ? words.slice(0, end + 1) : words.slice(0, 2)).join(' ');
}

export function gameId(game: ChessComGame): string {
  return game.uuid || game.url.split('/').filter(Boolean).pop() || game.url;
}

/** Turns one archive game into the player's view of it, or null if it can't be used. */
export function toGameRecord(game: ChessComGame, username: string): GameRecord | null {
  if (game.rules !== 'chess' || !game.pgn) return null;
  const user = username.toLowerCase();
  const color = game.white.username.toLowerCase() === user ? 'white' : game.black.username.toLowerCase() === user ? 'black' : null;
  if (!color) return null;
  const me = game[color];
  const them = color === 'white' ? game.black : game.white;
  const result: PlayerResult = me.result === 'win' ? 'win' : DRAWS.has(me.result) ? 'draw' : 'loss';

  const [pgn] = parsePgn(game.pgn);
  if (!pgn) return null;
  const start = startingPosition(pgn.headers);
  if (start.isErr) return null;
  const pos = start.value;

  const moves: PlayedMove[] = [];
  let ply = 0;
  for (const node of pgn.moves.mainline()) {
    const move = parseSan(pos, node.san);
    if (!move) break;
    const fen = makeFen(pos.toSetup());
    const uci = makeUci(move);
    const san = makeSanAndPlay(pos, move);
    let clock: number | undefined;
    for (const c of node.comments ?? []) {
      const parsed = parseComment(c);
      if (parsed.clock !== undefined) clock = parsed.clock;
    }
    moves.push({ ply, fen, uci, san, clock });
    ply++;
  }
  if (moves.length < 2) return null;

  const base = game.time_control.includes('/') ? undefined : Number.parseInt(game.time_control, 10);
  const opening = openingFromEcoUrl(pgn.headers.get('ECOUrl') ?? game.eco);
  return {
    id: gameId(game),
    url: game.url,
    endTime: game.end_time,
    timeClass: game.time_class,
    timeControl: game.time_control,
    baseSeconds: Number.isFinite(base) ? base : undefined,
    rated: game.rated,
    color,
    playerRating: me.rating,
    opponent: them.username,
    opponentRating: them.rating,
    result,
    eco: pgn.headers.get('ECO'),
    opening,
    openingFamily: openingFamily(opening),
    moves,
    finalFen: makeFen(pos.toSetup()),
  };
}
