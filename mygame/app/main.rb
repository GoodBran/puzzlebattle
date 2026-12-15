# Blunder Dungeon: the engine calls tick every frame.
# Phase 1: the puzzle room, playing puzzles mined from your own games.

require 'app/chess/position.rb'
require 'app/puzzles/session.rb'
require 'app/ui/ui.rb'
require 'app/ui/board_view.rb'
require 'app/room.rb'
require 'app/dev/snapshot.rb'

# Your puzzles (data/puzzles.json, from the miner) if they're there, else the samples.
def load_puzzles
  [['data/puzzles.json', 'your games'], ['puzzles/sample.json', 'the sample set']].each do |path, label|
    raw = $gtk.read_file(path)
    next unless raw
    data = $gtk.parse_json(raw)
    list = data && data['puzzles']
    return [list, data['username'] ? "#{label} (#{data['username']})" : label] if list && !list.empty?
  end
  [[], 'nowhere']
end

def tick(args)
  unless args.state.room
    puzzles, source = load_puzzles
    args.state.room = Room.new(puzzles, source)
  end
  args.state.room.tick(args)
  Snapshot.update(args)
end
