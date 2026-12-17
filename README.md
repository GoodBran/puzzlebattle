# Blunder Dungeon

A chess puzzle roguelike in DragonRuby. Clear three floors by solving positions, buying supplies and beating each boss. You can play offline with the 1,440 included Lichess puzzles or turn mistakes from your own games into monsters.

## Play

[**Play Blunder Dungeon online**](https://blunderdungeon.goodbran.com/) · [Game credits](https://blunderdungeon.goodbran.com/credits)

The browser version opens straight to the title screen with all 1,440 puzzles. Use a recent browser with WebAssembly, WebGL and site storage enabled. On a phone, turn it sideways and tap a piece and its destination. Stockfish analysis runs on your device.

Choose **Make puzzles from Chess.com** or press **I** to play mistakes from your own games. You only need a public username. [How personal puzzles work](#personal-puzzles)

Choose **Menu → Save & return** before closing the tab. **Continue** resumes the latest checkpoint in the same browser profile. Clearing site data also clears your run and any imported puzzles.

### Desktop

On macOS, place DragonRuby at `dragonruby-gtk-macos/dragonruby-macos/dragonruby` and run `./run` from the project root. On other systems, point your DragonRuby executable at the `mygame` directory. The engine is separate from this repository.

Press **Enter** to descend or continue your saved run. Open the field guide with **Tab** or the **?** button to pause, inspect relics or reduce effects. **M** toggles sound.

Click the **four corners** button beside **Exit** or press **F11** to switch between fullscreen and windowed play. The dungeon artwork fills the display while the board stays square. **Exit** closes the game from the title or run summary. During a run it pauses for confirmation. Press **Esc** to cancel or **Enter** to save and exit.

### Save and continue

The game saves one active run locally when you exit, including when you close the window or press **Cmd+Q** on macOS. It also checkpoints when you change screens and every five seconds of play. On reopening, choose **Continue** or press **Enter**. The puzzle clock stays paused while the game is closed and on the title screen.

Your route, purchases, relics, hints, board position, markings and analysis line carry over. If you left during **Play on**, continue the practice game and press **Esc** to return to the paused puzzle. Stockfish recalculates the evaluation when available.

Choose **New run** or press **N** on the title screen and confirm to start fresh. Confirming **End run** in the field guide discards your run. Victory and defeat clear it when you reach the summary. The two files in `mygame/data/continue-*.json` alternate so the previous checkpoint can be recovered after an interrupted write.

### Choose your board

Press **Tab**, then **B** to compare Walnut, Moss, Frost and Plum. Hover over a board or use the arrow keys to preview all twelve pieces. Click the board, press its number or press **Enter** to keep it. **Esc** cancels the preview. Press **Tab** to resume.

During a puzzle, **B** or the checkerboard button cycles colors immediately. Your choice is saved in `mygame/data/board.txt`. Walnut is the default. A dot marks a legal move, arcs mark a capture and the frame lights up the rank and file under your pointer.

### Plan a route

On the map, hover over a room to see a path to it. Right-click a reachable room to pin or unpin it. You can also left-click a room more than one step ahead. The teal line connects your stops. When two pins conflict, the new pin takes priority.

Press **Enter** to walk one step on the pinned route. Click any lit room or press **1–3** to choose a different route. The map recalculates which stops are still reachable. **C** clears the plan.

### Work out the chess

| Action | Control |
| --- | --- |
| Move a piece | Drag and drop, or click a piece and its destination |
| Draw an arrow | Right-drag between squares. Knight routes bend automatically |
| Mark a square | Right-click it |
| Choose a color | Hold Shift for green, Ctrl for red, or Alt/Option for blue |
| Draw without a secondary mouse button | Press **P**, pick a color and use the left button. Press **P** again to play |
| Erase | Repeat a mark to toggle it, **Z** to undo the last, **C** to clear all. A normal board click also clears marks |
| Try a line | Press **V** to play both sides from the current position. Press **V** again to return to the puzzle with your original annotations |
| Review a line | Use **Left** and **Right** to step, **Home** to rewind. In practice you can play a new move after stepping back |
| Promote | Click the piece or press **1–4** for queen, rook, bishop or knight |
| Get a hint | Press **H** to reveal the piece. A second scroll shows its destination |
| Retry after defeat | Press **R** to play from the missed position with unlimited attempts |

**Try a line** lets you explore legal moves while the puzzle clock keeps running. Neither practice nor drawing spends hearts or hints.

### Play on with Stockfish

On macOS, `./run` starts Stockfish locally when available. Look for the black and white bar next to the board. **E** or a click on the score strip hides or restores the bar and grades. A positive score favors White, a negative score favors Black, and **+M3** means White can force mate in three. The bar rotates with the board and the numbers always use White's perspective.

Press **S** or click **Play on** to practice against Stockfish from the position you see. This works during a puzzle, in a variation, in a solved line and after defeat. At checkmate or a draw, step back to a playable position first. Stockfish moves first if it's the other side's turn.

| Key | In Play on |
| --- | --- |
| **U** | Take back your last move and any reply |
| **X** | Switch sides and rotate the board |
| **R** | Restart from the position you entered with |
| **Esc** | Return to the same puzzle or review, with the clock and rewards preserved |

The bar follows the current board. The grade follows your move, even if the puzzle rolls it back. For example, `Nc6 > -0.37` shows what the position after Nc6 was worth. **Play on** also shows the scores before and after your move and the engine's preferred alternative. Puzzle rewards still follow the saved solution and its accepted alternatives.

A badge appears beside the piece you moved. Look for **!!** Brilliant, **★** Best, **!** Excellent, **✓** Good, **?!** Inaccuracy, **?** Mistake or **??** Blunder. If an automatic reply captures that piece, the game briefly holds the position so you can read the badge. This extra time is free on the puzzle clock. Press **E** to hide all evaluation feedback.

Grades are local estimates. The game converts Stockfish scores to the same winning-chance scale as the puzzle miner. Drops of 2, 5, 10 and 20 percentage points start **Good**, **Inaccuracy**, **Mistake** and **Blunder** respectively. Smaller drops earn **Excellent**. The engine's top move usually earns **Best**, as does checkmate. **Brilliant** requires a sound top move offering at least two points of material after a possible recapture, with another legal choice and a roughly level or better position afterward.

The launcher uses Ruby and searches for `stockfish` on your PATH and in the usual Homebrew directories, then tries the miner's installed single-threaded Stockfish with Node. Set `STOCKFISH_PATH` to an executable or use `STOCKFISH_PATH=off ./run` to skip analysis. Search stops at depth 14 or 300 ms per position. The launcher uses a private temporary folder in `mygame/tmp` and removes it on exit. Launching DragonRuby directly or without an available engine keeps the original puzzle modes.

### Stay alive

A wrong legal move costs a heart unless a potion or relic protects you. Shrines let you retry safely and recover health. Every three consecutive first-try solves earn a hint scroll. Each boss phase counts separately. At the Pawnbroker, click a card or press its number to buy items or sell an extra scroll for 15 gold.

Completed runs save the best streak and victory count locally in `mygame/data/record.txt`.

## Personal puzzles

On the [web title screen](https://blunderdungeon.goodbran.com/), press **I**, enter a Chess.com username and choose **20**, **50**, **100** or **All**. Select **Generate** to look for missed tactics on that player's side. The scan starts with the newest finished standard games. **All** covers the available public archive and can take hours on large accounts.

Each finished analysis saves automatically, even if Stockfish finds no puzzle. Choose **Pause** or use the puzzles already found. To continue later, press **I**, select the player under **Saved puzzles** and choose **Resume**. A game interrupted mid-analysis starts over. **Update** checks the selected number of recent games, skips games already analyzed and adds new positions to the same player's collection. Expanding from 20 to 50 games reuses the first 20 if the history hasn't changed.

**Play saved** loads the selected collection without fetching games or analyzing them again. Each player has a separate collection in this browser profile. Switching to built-in puzzles keeps all collections. Clearing the site's data removes them. For collections over 256 positions, **Play saved** draws a fresh random selection of 256 to keep run checkpoints small. All positions stay in the library.

Choose a **Ghost** room first to play your own position. **Your game** shows the original move number. The included Lichess set supplies Echo rooms and fills gaps in short collections. To change accounts or switch back to built-in puzzles, press **I** on the title screen again. A paused run keeps its original puzzles until you confirm **Start fresh**.

The game sends the username through its Cloudflare Worker to the [Chess.com public API](https://support.chess.com/en/articles/9650547-what-is-the-pubapi-and-how-do-i-use-it). The Worker streams public archives back without writing them to game storage. Stockfish runs locally. IndexedDB holds puzzle positions, solutions and a short record of each checked game so the browser can reuse results. The game does not save raw archives or require Chess.com credentials. Blunder Dungeon is not affiliated with Chess.com.

The browser uses depth 8 for scanning and 13 for verification. For deeper analysis on desktop, follow the [miner guide](miner/README.md) and put its generated `puzzles.json` at `mygame/data/puzzles.json`. Restart the game to use your positions.

## Development

Run all Ruby checks from the project root with Ruby and Minitest installed.

```sh
ruby -I. -e 'Dir["tools/test_*.rb"].each { |file| require file }'
```

The tests cover legal moves, puzzle solutions, route planning, room rewards, save recovery, move grades, simulated input and a live engine check when Stockfish is available. The [snapshot helper](mygame/app/dev/snapshot.rb) can stage screens for visual checks in a separate game copy. Seeded runs leave the player's save files alone.

The bundled puzzles come from the Lichess puzzle database (CC0). See [the importer](tools/import_lichess.rb) for selection criteria.

### Build and publish the website

The [release script](release) uses DragonRuby's HTML5 publisher (tested with 7.23 on macOS), Ruby, Git and unzip. Set `DRAGONRUBY_DIR` if the directory containing `dragonruby-publish` is elsewhere.

Run the browser and Worker tests with `node --test tools/test_*.cjs`. To build the playable site, run the following from the project root.

```sh
pnpm --dir miner install --frozen-lockfile
./release build
```

This replaces `site/dist` with a static site. The build stages tracked game code, fonts, sprites, sounds, metadata and bundled puzzles in a temporary directory. Saves, personal imports, raw downloads and local credentials stay out of the export. The browser loads [Stockfish.js 19.0.2 Lite](https://github.com/nmrugg/stockfish.js/tree/v19.0.2) in a dedicated worker on the first evaluation. Its GPL v3 license ships in `stockfish/Copying.txt`.

To host the game, serve `site/dist` at the origin root over HTTPS or localhost with the isolation headers in [site/_headers](site/_headers). DragonRuby needs these for shared memory. Personal imports also need the [Worker](site/worker.mjs) endpoint at `POST /api/games`. The browser miner bundles [chessops](https://github.com/niklasf/chessops) 0.15.2 with esbuild. Its GPL v3 license ships in `chessops-license.txt`.

### Production deployment

Every push to `main` runs [Deploy Blunder Dungeon](.github/workflows/deploy.yml) on GitHub Actions. It tests the game, Worker and miner, then uses `./release ci` to package the web files in `site/ci`. The [publisher](tools/publish.mjs) uploads changed files by SHA-256 to private Cloudflare R2 storage. It switches the active release after the uploads succeed and checks the revision. [The public version endpoint](https://blunderdungeon.goodbran.com/version.json) shows the deployed commit. To retry a release, run the workflow on `main`.

The deployment key is scoped to this site's upload API. The GitHub Actions secret `BLUNDER_DEPLOY_KEY` and Worker secret `DEPLOY_KEY` must match. The [Worker configuration](site/worker.config.json) binds the private `blunderdungeon-releases` bucket. GitHub needs neither a Cloudflare account token nor the DragonRuby toolkit.

For changes to the Worker itself, its bindings or the underlying DragonRuby runtime, sign in with the Cloudflare `cf` CLI and run `./release web` locally. This refreshes the Worker and fallback assets. The current R2 release remains active. When upgrading DragonRuby, update [the runtime file metadata](site/runtime.json) to match the engine-supplied files in the new local `site/dist/manifest.json` and verify that the CI and local manifests agree before pushing.

### Artwork

The chess pieces are pixel art adaptations of Cburnett’s [Wikimedia Commons diagrams](mygame/sprites/pieces/CREDITS.txt), licensed under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). Each drawing fits a 64 × 64 playing square with stepped edges and light shading. The game includes the rendered PNGs and works offline.

To rebuild the sprites, install `rsvg-convert` (`brew install librsvg` on macOS) and run [`ruby tools/bake_sprites.rb`](tools/bake_sprites.rb). The [piece renderer](tools/chess_art.rb) reads the [local SVGs](tools/pieces). Pass an optional PNG filename to preview all twelve pieces on the four [board themes](mygame/app/ui/board_view.rb). The same command rebuilds the [board artwork](tools/board_art.rb), monsters, items and effects.

The entrance and hall were made with the built-in image generator using the [entrance prompt](tools/entrance-prompt.txt) and [hall prompt](tools/hall-prompt.txt).
