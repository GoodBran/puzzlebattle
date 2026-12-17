# The game: which screen is showing, and the run in progress. Each screen
# has tick(args) and moves on with game.goto.
class Game
  CHECKPOINT_TICKS = 5 * 60
  attr_reader :data, :source, :run, :screen, :best_streak, :victories, :engine, :saved_screen
  attr_reader :importing, :import_error

  def initialize(data, source, engine = Stockfish.new($gtk), window = WindowControls.new($gtk), storage = $gtk)
    @window = window
    @engine = engine
    @data = data
    @source = source
    @storage = storage
    record = (@storage && @storage.read_file('data/record.txt')) || ''
    best, wins = record.split(' ')
    @best_streak = (best || 0).to_i
    @victories = (wins || 0).to_i
    @saves = RunSave.new(storage)
    @saved_screen = @saves.load do |saved|
      @run = Run.resume(@data, saved['run'])
      @show_engine = saved['show_engine'] != false
      restore_screen(saved['screen'])
    end
    @run = nil unless @saved_screen
    @screen = TitleScreen.new(self)
  end

  def tick(args)
    @engine.tick
    if @importing
      @screen.tick(args)
      receive_library
      return
    end
    action = @window.handle?(args, @screen, @live_run) { save_progress }
    if action == :menu
      @saved_screen = @screen if @live_run
      @show_engine = @engine.shown?
      @live_run = false
      goto(TitleScreen.new(self))
    end
    return if action
    keys = args.inputs.keyboard.key_down
    hud = !@guide && !@screen.is_a?(TitleScreen) && !@screen.is_a?(RunEndScreen)
    if keys.tab || keys.question_mark || (hud && UI.clicked?(args.inputs.mouse, Hud.guide_rect))
      toggle_guide
    end
    (@guide || @screen).tick(args)
    @window.render(Fx.out, args.inputs.mouse)
    save_progress if @live_run && (@checkpoint_in -= 1) <= 0
    if @live_run && @save_failed
      UI.panel(Fx.out, 850, Hud.top + 68, 392, 48, :panel, :ink, :danger, false)
      UI.text(Fx.out, 1046, Hud.top + 78, 'Save failed. Retrying automatically.', 26, :danger, anchor_x: 0.5)
    end
  end

  # The site opens a native username dialog and runs Stockfish in a worker.
  # Only the selected puzzles cross into the game, never the full archive.
  def import_games
    @import_error = nil
    info = { username: @data['username'], saved: !!@saved_screen }
    @storage.write_file('tmp/fish-web/library', '')
    request = RunSave.json(info) + "\n"
    @storage.write_file('tmp/fish-web/import', request)
    raise 'Import failed' unless @storage.read_file('tmp/fish-web/import') == request
    @importing = true
  rescue StandardError
    @import_error = 'Could not start import. Check browser storage.'
  end

  def receive_library
    raw = @storage.read_file('tmp/fish-web/library')
    return unless raw && raw.end_with?("\n")
    @importing = false
    return if raw == "cancel\n"
    bundled = raw == "bundled\n"
    data = bundled ? { 'bundled' => true, 'puzzles' => @data['echoes'] } : @storage.parse_json(raw)
    raise 'Missing puzzles' unless data && data['puzzles'] && !data['puzzles'].empty?
    body = bundled ? '{}' : raw
    @storage.write_file('data/puzzles.json', body)
    raise 'Save failed' unless @storage.read_file('data/puzzles.json') == body
    @data = data.merge('web' => true, 'echoes' => @data['echoes'])
    @source = bundled ? 'Lichess' : "#{data['username']}'s games"
    if bundled || @saved_screen
      goto(TitleScreen.new(self, !bundled))
    else
      new_run
    end
  rescue StandardError
    @importing = false
    @import_error = 'Could not save puzzles. Check browser storage.'
  end

  def toggle_guide
    live = !@screen.is_a?(TitleScreen) && !@screen.is_a?(RunEndScreen)
    @screen.cancel_gesture if @screen.respond_to?(:cancel_gesture)
    @guide = @guide ? nil : Guide.new(self, live ? @run : nil)
    Sfx.play('tick', 0.45)
  end

  def goto(screen)
    @guide = nil
    @screen = screen
    @checkpoint_in = 0
    Fx.reset
    Fx.fade_in(8)
  end

  def new_run(seed = nil)
    @live_run = seed.nil?
    @saved_screen = nil
    @run = Run.new(@data, seed || rand(2_000_000_000) + 1)
    goto(MapScreen.new(self))
  end

  def continue_run
    return unless @saved_screen
    @live_run = true
    @engine.toggle if @engine.available? && @engine.shown? != @show_engine
    goto(@saved_screen)
    @saved_screen = nil
  end

  def save_progress
    @checkpoint_in = CHECKPOINT_TICKS
    return true unless @live_run && @screen.respond_to?(:save_data)
    saved = @saves.write(run: @run.save_data, screen: @screen.save_data,
                         show_engine: !@engine.available? || @engine.shown?)
    @save_failed = !saved
    saved
  end

  def abandon_run
    return false if @live_run && !@saves.clear
    @live_run = false
    @run = nil
    goto(TitleScreen.new(self))
    true
  end

  def restore_screen(saved)
    case saved['kind']
    when 'map'
      MapScreen.new(self)
    when 'shop'
      ShopScreen.new(self, stock: @run.floor[:stock])
    when 'room', 'rewards'
      type = saved['type'].to_sym
      raise 'Invalid room' unless Run::GOLD.key?(type)
      room = { type: type, floor: @run.floor_index, node: @run.node, puzzles: saved['puzzles'] }
      if type == :boss
        room[:boss] = @run.floor[:boss]
        room[:puzzles] = room[:boss][:puzzles]
      end
      return PuzzleRoom.new(self, room, saved) if saved['kind'] == 'room'
      ResultScreen.new(self, room, RunSave.fields(saved['gains']), RunSave.fields(saved['info']), saved)
    when 'practice'
      raise 'Missing practice puzzle' unless saved['parent']['kind'] == 'room'
      parent = restore_screen(saved['parent'])
      PlayOnScreen.new(self, parent.displayed_line, saved['side'], parent, saved)
    else
      raise 'Unknown saved screen'
    end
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
    if @live_run
      @best_streak = [@run.stats[:best_streak], @best_streak].max
      @victories += 1 if @run.won?
      @saves.clear
      @storage.write_file('data/record.txt', "#{@best_streak} #{@victories}") if @storage
      @live_run = false
    end
    goto(RunEndScreen.new(self, room, info))
  end

  def back_to_map
    if @run.won?
      run_over(nil, {})
    else
      @run.next_floor! if @run.state == :cleared
      goto(MapScreen.new(self))
    end
  end

  def puzzle_count
    (@data['puzzles'] || []).length
  end
end
