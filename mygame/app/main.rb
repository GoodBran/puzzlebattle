# Blunder Dungeon: the engine calls tick every frame.

require 'app/chess/position.rb'
require 'app/puzzles/session.rb'
require 'app/dungeon/rng.rb'
require 'app/dungeon/relics.rb'
require 'app/dungeon/run.rb'
require 'app/ui/ui.rb'
require 'app/ui/board_view.rb'
require 'app/ui/hud.rb'
require 'app/room.rb'
require 'app/screens/title.rb'
require 'app/screens/map_screen.rb'
require 'app/screens/shop.rb'
require 'app/screens/result.rb'
require 'app/screens/run_end.rb'
require 'app/game.rb'
require 'app/dev/snapshot.rb'

# Your puzzles (data/puzzles.json, from the miner) if they're there, else the samples.
def load_puzzles
  [['data/puzzles.json', 'your games'], ['puzzles/sample.json', 'the sample set']].each do |path, label|
    raw = $gtk.read_file(path)
    next unless raw
    data = $gtk.parse_json(raw)
    list = data && data['puzzles']
    return [data, data['username'] ? "#{data['username']}'s games" : label] if list && !list.empty?
  end
  [{ 'puzzles' => [] }, 'nowhere']
end

def tick(args)
  unless args.state.game
    data, source = load_puzzles
    args.state.game = Game.new(data, source)
  end
  args.state.game.tick(args)
  Snapshot.update(args)
end
