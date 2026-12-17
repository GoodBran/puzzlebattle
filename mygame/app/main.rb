# Blunder Dungeon: the engine calls tick every frame.

require 'app/chess/position.rb'
require 'app/chess/line.rb'
require 'app/chess/stockfish.rb'
require 'app/puzzles/session.rb'
require 'app/run_save.rb'
require 'app/dungeon/rng.rb'
require 'app/dungeon/relics.rb'
require 'app/dungeon/run.rb'
require 'app/ui/ui.rb'
require 'app/ui/window_controls.rb'
require 'app/ui/bestiary.rb'
require 'app/ui/board_view.rb'
require 'app/ui/board_input.rb'
require 'app/ui/line_controls.rb'
require 'app/ui/evaluation.rb'
require 'app/ui/hud.rb'
require 'app/generated/eleven.rb'
require 'app/fx/sfx.rb'
require 'app/fx/music.rb'
require 'app/fx/fx.rb'
require 'app/room.rb'
require 'app/screens/title.rb'
require 'app/screens/board_picker.rb'
require 'app/screens/guide.rb'
require 'app/screens/map_screen.rb'
require 'app/screens/shop.rb'
require 'app/screens/result.rb'
require 'app/screens/run_end.rb'
require 'app/screens/play_on.rb'
require 'app/game.rb'
require 'app/dev/snapshot.rb'

# Prefer mined games, then the full Lichess set, then the three samples.
def load_puzzles
  data, label = load_own_puzzles
  data['web'] = true if $gtk.platform?(:web)
  raw = $gtk.read_file('puzzles/echo.json')
  echo = raw && $gtk.parse_json(raw)
  data['echoes'] = (echo && echo['puzzles']) || []
  if data['bundled'] && !data['echoes'].empty?
    data['puzzles'] = data['echoes']
    label = 'Lichess'
  end
  [data, label]
end

def load_own_puzzles
  [['data/puzzles.json', 'your games'], ['puzzles/sample.json', 'the sample set']].each do |path, label|
    raw = $gtk.read_file(path)
    next unless raw
    data = $gtk.parse_json(raw)
    list = data && data['puzzles']
    next unless list && !list.empty?
    data['bundled'] = true if path == 'puzzles/sample.json'
    return [data, data['username'] ? "#{data['username']}'s games" : label]
  end
  [{ 'puzzles' => [], 'bundled' => true }, 'nowhere']
end

# Which track a screen plays.
def music_for(game)
  s = game.screen
  case s
  when TitleScreen then 'title'
  when PuzzleRoom then s.boss? ? 'boss' : 'puzzle'
  when PlayOnScreen then 'puzzle'
  when ShopScreen then 'shop'
  when RunEndScreen then game.run.won? ? 'victory' : 'defeat'
  else 'explore'
  end
end

def tick(args)
  UI.resize(args.grid.allscreen_rect)
  args.outputs.background_color = [24, 14, 25]
  unless args.state.game
    args.state.shot_at = false
    args.state.auto = false
    BoardView.load_theme
    data, source = load_puzzles
    args.state.game = Game.new(data, source)
  end
  game = args.state.game
  Sfx.toggle_mute if args.inputs.keyboard.key_down.m
  Sfx.ambience
  Music.want(music_for(game))
  Music.update
  Fx.begin_frame
  game.tick(args)
  Fx.update
  Fx.flush(args.outputs.primitives)
  Snapshot.update(args)
end

# Also runs for the window close button and the system quit shortcut.
def shutdown(args)
  game = args.state.game
  game.save_progress if game
end
