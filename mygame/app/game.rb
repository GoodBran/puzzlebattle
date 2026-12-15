# The game: which screen is showing, and the run in progress. Each screen
# has tick(args) and moves on with game.goto.
class Game
  attr_reader :data, :source, :run, :screen

  def initialize(data, source)
    @data = data
    @source = source
    @screen = TitleScreen.new(self)
  end

  def tick(args)
    @screen.tick(args)
  end

  def goto(screen)
    @screen = screen
    Fx.fade_in(12)
  end

  def new_run(seed = nil)
    @run = Run.new(@data, seed || rand(2_000_000_000) + 1)
    goto(MapScreen.new(self))
  end

  # Where a room leads: into a puzzle, the shop, or back to the map.
  def enter_room(room)
    case room[:type]
    when :shop then goto(ShopScreen.new(self, room))
    else goto(PuzzleRoom.new(self, room))
    end
  end

  def room_done(room, gains, info)
    goto(ResultScreen.new(self, room, gains, info))
  end

  def run_over(room, info)
    goto(RunEndScreen.new(self, room, info))
  end

  def back_to_map
    if @run.won?
      goto(RunEndScreen.new(self, nil, {}))
    else
      @run.next_floor! if @run.state == :cleared
      goto(MapScreen.new(self))
    end
  end

  def puzzle_count
    (@data['puzzles'] || []).length
  end
end
