# Blunder Dungeon puzzle miner

Phase 0 of Blunder Dungeon: reads a player's Chess.com games, finds the moves
they got wrong, and turns them into puzzles, monsters and bosses.

```sh
pnpm install
pnpm mine <chess.com username>            # last 200 blitz, rapid and daily games
pnpm mine <username> --games 50 --months 2
pnpm test
```

It writes two files to `out/<username>/`:

- `puzzles.json`: puzzles, monsters and bosses, for the game to load.
- `review.html`: open it in a browser to check puzzles by hand. Try each one,
  reveal the answer, mark it Fair, Unfair or Unsure, and download your verdicts.

Phase 0 is done when most of 50 reviewed puzzles feel fair and feel like yours.

## How it works

1. **Fetch.** Monthly archives from the Chess.com public API, newest first.
   Past months are cached in `cache/<username>/`, since they never change.
2. **Quick pass.** Stockfish at depth 12 on every position you faced and every
   position you left. A move is a mistake when your chance of winning falls by
   20 points or more (from at least 35%), or when you missed a mate in 4 or less.
3. **Deep pass.** Depth 18 with the two best moves. A position is kept only if
   one move is clearly best (20 points ahead of the next), so no puzzle has two
   right answers. Several mates in one are all accepted.
4. **Solution.** Mates are followed to the end. Other puzzles continue while
   your next move is still the only good one and is a capture, check or
   promotion, up to 3 of your moves.
5. **Monsters** come from what the solution does: back-rank mate, other mates,
   fork, pin, discovered attack, free piece, only defence, or time trouble.
6. **Bosses** are openings you keep losing with one colour: forming at 4 losses,
   awake at 8.

Engine results are cached in `cache/<username>/evals.jsonl`, so a stopped run
picks up where it left off and a rerun is fast.

## Engine

Uses the `stockfish` npm package (Stockfish 19, WebAssembly, one thread per
process) and runs one process per core minus two. For speed, install a native
Stockfish and pass `--engine /path/to/stockfish` or set `STOCKFISH_PATH`.
Stockfish is GPL-3.0; it runs as a separate program and is not bundled.
