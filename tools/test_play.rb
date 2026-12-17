# Real screens with frame-by-frame input, no window, sound or player files.
# Run: ruby tools/test_play.rb
require 'minitest/autorun'
require 'json'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/main'

class PlayTest < Minitest::Test
  Point = Struct.new(:x, :y)
  Button = Struct.new(:click, :up)
  Buttons = Struct.new(:left, :right)
  Mouse = Struct.new(:x, :y, :buttons, :button_left, :button_right)
  Inputs = Struct.new(:keyboard, :mouse)
  Frame = Struct.new(:inputs)
  Window = Struct.new(:full, :quits) do
    def window_fullscreen?
      full
    end

    def toggle_window_fullscreen
      self.full = !full
    end

    def request_quit
      self.quits += 1
    end
  end
  KEYS = %i[tab question_mark escape home enter space one two three four five six
            right left backspace h p b z c v r n t m f e s u x i f11 shift control alt].freeze
  Keys = Struct.new(*KEYS)
  Keyboard = Struct.new(:key_down) do
    def key_down_or_held?(key)
      key_down[key]
    end
  end

  LINE = { 'id' => 'test-line', 'fen' => 'r1bqkbnr/ppp2ppp/2n1p3/8/4P3/1PN5/P1QPNPPP/R1B1KB1R b KQkq - 2 7',
           'monster' => 'forkSpider', 'color' => 'black', 'solution' => %w[c6b4 c2b1 b4d3] }.freeze
  SAMPLES = JSON.parse(File.read(File.expand_path('../mygame/puzzles/sample.json', __dir__)))['puzzles']
  ECHO = JSON.parse(File.read(File.expand_path('../mygame/puzzles/echo.json', __dir__)))['puzzles']

  def setup
    Fx.reset
    @window = Window.new(false, 0)
    @game = Game.new({ 'puzzles' => SAMPLES }, 'sample', Stockfish.new(nil), WindowControls.new(@window))
    @game.new_run(1234)
    @run = @game.run
    @board = BoardView.new(48, 116, 64)
    @left = @right = false
    open_room(LINE)
  end

  def teardown
    UI.resize(x: 0, y: 0, w: 1280, h: 720)
  end

  def open_room(puzzle)
    @game.enter_room(type: :ghost, puzzles: [puzzle])
    @room = @game.screen
    @board.flipped = puzzle['color'] == 'black'
    @pen = @room.instance_variable_get(:@input)
  end

  def point(at)
    x, y = at.is_a?(String) ? @board.center(Position.parse_square(at)) : at
    Point.new(x, UI::H - y)
  end

  def frame(at = [0, 0], event = nil, *keys)
    p = point(at)
    down = Keys.new
    keys.each { |key| down[key] = true }
    left = Button.new
    right = Button.new
    case event
    when :left then left.click = p; @left = true
    when :right then right.click = p; @right = true
    when :left_up then left.up = p; @left = false
    when :right_up then right.up = p; @right = false
    end
    mouse = Mouse.new(p.x, p.y, Buttons.new(left, right), @left, @right)
    Fx.begin_frame
    @game.tick(Frame.new(Inputs.new(Keyboard.new(down), mouse)))
    Fx.update
    Fx.flush([])
  end

  def key(k)
    frame([0, 0], nil, k)
  end

  def drag(a, b, button = :left, *keys)
    frame(a, button, *keys)
    frame(b, nil, *keys)
    frame(b, button == :left ? :left_up : :right_up, *keys)
  end

  def click(at, button = :left)
    drag(at, at, button)
  end

  # Use the real request/response client with deterministic UCI replies.
  class PuzzleEngine
    def cli_arguments
      { fish: 'fish-practice' }
    end

    def write_file(_path, data)
      p = Position.from_fen(data.chomp)
      move = %w[c6b4 c2b1 b4d3 c4g8 f8g8 h6f7].find { |uci| p.move_from_uci(uci) } || p.legal_moves.first.uci
      cp = p.turn == 'b' ? 800 : -800
      cp = 0 if p.fullmove > 7 && p[Position.parse_square('c6')] == 'n'
      mate = { 'c4g8' => 2, 'f8g8' => -1, 'h6f7' => 1 }[move]
      score = mate ? "mate #{mate}" : "cp #{cp}"
      @response = "#{data}14 #{score} #{move}"
    end

    def read_file(_path)
      @response
    end
  end

  def with_engine
    @game = Game.new({ 'puzzles' => SAMPLES }, 'sample', Stockfish.new(PuzzleEngine.new))
    @game.new_run(1234)
    @run = @game.run
    open_room(LINE)
    5.times { frame }
  end

  def badges
    Fx.out.select { |p| p[:path].to_s.start_with?('sprites/board/grades/') }
  end

  def assert_badge(grade, square)
    assert_equal ["sprites/board/grades/#{grade}.png"], badges.map { |p| p[:path] }
    icon = badges.first
    x, y = @board.square_xy(Position.parse_square(square))
    assert_equal x + 56, icon[:x] + icon[:w] / 2
    assert_equal y + 8, UI::H - icon[:y] - icon[:h] / 2
  end

  def test_badge_survives_the_reply_and_a_rejected_move_returns_with_the_piece
    with_engine
    assert_empty badges
    drag('c6', 'b4')
    40.times { frame }
    assert_badge(:best, 'b4')
    key(:e)
    assert_empty badges
    key(:e)
    assert_badge(:best, 'b4')
    drag('b4', 'c6')
    15.times { frame }
    assert_badge(:blunder, 'b4')
    click('b4')
    assert_empty badges
    key(:v)
    assert_empty badges
    drag('b4', 'c6')
    10.times { frame }
    assert_badge(:blunder, 'c6')
    key(:home)
    assert_empty badges
    key(:v)
    assert_badge(:blunder, 'b4')
  end

  def test_capture_waits_briefly_for_badge_and_playback_tracks_the_piece
    with_engine
    open_room(LINE.merge('fen' => '5r1k/6pp/7N/8/2Q5/8/8/6K1 w - - 0 1',
                         'color' => 'white', 'solution' => %w[c4g8 f8g8 h6f7]))
    5.times { frame }
    click('c4')
    click('g8')
    5.times { frame }
    assert_empty badges # The queen is still moving.
    23.times { frame }
    assert_badge(:brilliant, 'g8')
    seconds = @room.seconds
    6.times { frame }
    assert_equal seconds, @room.seconds
    assert_badge(:brilliant, 'g8')
    22.times { frame }
    assert_equal 'r', @room.session.position[Position.parse_square('g8')]
    assert_empty badges
    drag('h6', 'f7')
    10.times { frame }
    assert_badge(:best, 'f7')
    2.times { key(:left) }
    assert_badge(:brilliant, 'g8')
    key(:home)
    assert_empty badges
  end

  def test_engine_game_keeps_the_puzzle_on_pause
    with_engine
    key(:h)
    drag('c6', 'b4', :right)
    marks = @pen.marks.dup
    click([1160, 652])
    practice = @game.screen
    assert_instance_of PlayOnScreen, practice
    elapsed = @room.seconds
    assert_equal 'b', practice.side
    drag('c6', 'b4')
    key(:tab)
    40.times { frame }
    assert_equal 1, practice.line.index
    key(:tab)
    40.times { frame }
    assert_equal %w[Nb4 Qb1], practice.line.notation
    assert_equal :best, practice.review.grade
    drag('b4', 'c6')
    12.times { frame }
    assert_equal :blunder, practice.review.grade
    assert_badge(:blunder, 'c6')
    assert_equal 'Nd3+', practice.review.best_san
    key(:u)
    40.times { frame }
    assert_equal 2, practice.line.index
    assert_badge(:best, 'b4')
    drag('b4', 'd3')
    assert_equal %w[Nb4 Qb1 Nd3+], practice.line.notation
    key(:escape)
    assert_same @room, @game.screen
    assert_equal elapsed, @room.seconds
    assert_equal LINE['fen'], @room.session.position.fen
    assert_equal marks, @pen.marks
    assert_equal 1, @room.session.hints
    assert_equal 1, @run.items['hint']
    assert_equal 0, @run.stats[:puzzles]
    assert_equal Run::START_HP, @run.hp
    assert_equal 0, @run.gold
  end

  def test_hidden_evaluation_and_changing_sides_still_allow_engine_moves
    with_engine
    key(:e)
    refute @game.engine.shown?
    key(:s)
    practice = @game.screen
    key(:x)
    assert_equal 'w', practice.side
    40.times { frame }
    assert_equal ['Nb4'], practice.line.notation
    key(:u)
    assert_equal 1, practice.line.index
    key(:r)
    key(:x)
    40.times { frame }
    assert_equal 0, practice.line.index
    click([693, 562])
    assert @game.engine.shown?
    key(:escape)
    assert_same @room, @game.screen
  end

  def test_engine_plays_on_from_the_displayed_cursor_and_preserves_rewards
    with_engine
    drag('c6', 'b4')
    31.times { frame }
    drag('b4', 'c6')
    12.times { frame }
    review = @room.instance_variable_get(:@review)
    assert_equal :blunder, review.grade
    refute_equal review.after.fen, @room.session.position.fen
    drag('b4', 'd3')
    assert @room.finished?
    gold = @run.gold
    key(:home)
    key(:right)
    key(:s)
    practice = @game.screen
    assert_equal 'w', practice.line.position.turn
    40.times { frame }
    assert_equal ['Qb1'], practice.line.notation
    key(:escape)
    assert_equal 1, @room.instance_variable_get(:@line).index
    key(:enter)
    assert_equal gold, @run.gold
    assert_equal 1, @run.stats[:puzzles]
  end

  def test_play_on_from_defeat_and_return_to_retry
    with_engine
    5.times { @room.debug_wrong }
    PuzzleRoom::DEATH_DELAY.times { frame }
    lost = @game.screen
    assert_instance_of RunEndScreen, lost
    key(:s)
    assert_instance_of PlayOnScreen, @game.screen
    drag('c6', 'b4')
    36.times { frame }
    key(:escape)
    assert_same lost, @game.screen
    key(:r)
    drag('c6', 'b4')
    36.times { frame }
    assert_equal 2, lost.instance_variable_get(:@practice).step
    assert @run.lost?
    assert_equal 0, @run.hp
  end

  def test_round_trip_all_squares_and_edges
    [false, true].each do |flipped|
      @board.flipped = flipped
      64.times { |sq| assert_equal sq, @board.square_at(point(@board.center(sq))) }
      [[47, 116], [560, 116], [48, 628], [48, 115]].each { |xy| assert_nil @board.square_at(point(xy)) }
    end
  end

  def test_arrows_colors_toggle_and_no_gameplay_side_effects
    before = @room.session.position.fen
    frame('c6', :right)
    frame('b4')
    assert_equal [42, 25, BoardInput::COLORS[0]], @pen.preview
    assert_empty @pen.marks
    frame('b4', :right_up)
    assert_nil @pen.preview
    assert_equal 1, @pen.marks.size
    drag('c6', 'b4', :right, :shift)
    assert_equal [[42, 25, BoardInput::COLORS[1]]], @pen.marks
    click('a1', :right)
    assert_equal [0, 0, BoardInput::COLORS[2]], @pen.marks.last
    drag('a1', 'h8', :right, :alt)
    assert_equal [0, 63, BoardInput::COLORS[3]], @pen.marks.last
    drag('a1', 'h8', :right, :alt)
    assert_equal 2, @pen.marks.size
    drag('b1', 'c3', :right, :control)
    assert_equal BoardInput::COLORS[2], @pen.marks.last[2]
    key(:z)
    assert_equal 2, @pen.marks.size
    drag('c6', [620, 660], :right)
    click([650, 650], :right)
    click([993, 653], :right)
    assert_equal 2, @pen.marks.size
    assert_equal 2, @run.items['hint']
    assert_equal 0, @room.session.mistakes
    assert_equal before, @room.session.position.fen
    assert_nil @room.instance_variable_get(:@analysis)
    key(:c)
    assert_empty @pen.marks
  end

  def test_draw_tool_with_only_the_left_button
    click([76, 674])
    assert @pen.drawing
    click([338, 676])
    drag('c6', 'b4')
    assert_equal [[42, 25, BoardInput::COLORS[3]]], @pen.marks
    click('b4')
    assert_equal 2, @pen.marks.size
    click([400, 676])
    assert_equal 1, @pen.marks.size
    click([514, 676])
    assert_empty @pen.marks
    click('c6')
    key(:p)
    refute @pen.drawing
    assert_equal 0, @room.session.step
    click('c6')
    assert_empty @pen.marks
    click('b4')
    assert_equal :opponent, @room.session.status
  end

  def test_changing_board_colors_preserves_the_move_and_annotations
    initial = BoardView.theme
    click('c6')
    click([535, 676])
    refute_equal initial, BoardView.theme
    assert_equal 42, @pen.selected
    drag('c6', 'b4', :right)
    key(:b)
    assert_equal [[42, 25, BoardInput::COLORS.first]], @pen.marks
    current = BoardView.theme
    click([535, 676])
    assert_empty @pen.marks
    assert_equal current, BoardView.theme
    key(:b)
    key(:b)
    assert_equal initial, BoardView.theme
    assert_equal LINE['fen'], @room.session.position.fen
    assert_equal 0, @room.session.mistakes
  end

  def test_board_picker_previews_without_changing_the_paused_puzzle
    elapsed = @room.seconds
    original = BoardView.theme
    key(:tab)
    click([282, 500])
    frame([1116, 441])
    assert_equal original, BoardView.theme
    key(:escape)
    assert_equal original, BoardView.theme
    key(:b)
    key(:right)
    key(:enter)
    refute_equal original, BoardView.theme
    key(:b)
    key(:three)
    assert_equal 'Frost', BoardView.theme
    key(:b)
    click([1116, 441])
    assert_equal 'Plum', BoardView.theme
    assert_equal elapsed, @room.seconds
    key(:tab)
    assert_same @room, @game.screen
  ensure
    BoardView.theme = original
  end

  def test_illegal_drag_and_interrupted_gestures_never_spend_a_heart
    drag('c6', 'c5')
    drag('c6', [0, 0])
    frame('c6', :left)
    frame('b4', :right)
    frame('b4', :left_up)
    frame('b4', :right_up)
    frame('c6', :right)
    key(:escape)
    frame('b4', :right_up)
    assert_nil @pen.preview
    assert_empty @pen.marks
    assert_equal 0, @room.session.step
    assert_equal 0, @room.session.mistakes
    assert_equal 1, @run.items['undo']
  end

  def test_mark_then_drag_correct_move_reply_and_review
    drag('c6', 'b4', :right)
    drag('c6', 'b4')
    assert_empty @pen.marks
    assert_equal :opponent, @room.session.status
    PuzzleRoom::REPLY_DELAY.times { frame }
    assert_equal :player, @room.session.status
    click('b4')
    click('d3')
    assert @room.finished?
    line = @room.instance_variable_get(:@line)
    assert_equal %w[Nb4 Qb1 Nd3+], line.notation
    key(:home)
    assert_equal LINE['fen'], line.position.fen
    key(:right)
    assert_equal 1, line.index
    key(:left)
    assert_equal 0, line.index
    key(:enter)
    assert_instance_of MapScreen, @game.screen
    assert_equal 25, @run.gold
  end

  def test_variations_play_both_sides_branch_and_restore
    key(:v)
    variation = @room.instance_variable_get(:@analysis)
    drag('c6', 'b4')
    drag('c2', 'b1')
    assert_equal '7... Nb4 8. Qb1', variation.caption
    key(:left)
    assert_equal 'w', variation.position.turn
    key(:right)
    assert_equal 'b', variation.position.turn
    key(:home)
    drag('c6', 'd4')
    assert_equal ['Nd4'], variation.notation
    assert variation.at_end?
    key(:h)
    key(:escape)
    assert_nil @room.instance_variable_get(:@analysis)
    assert_equal LINE['fen'], @room.session.position.fen
    assert_equal 0, @room.session.mistakes
    assert_equal 0, @room.session.step
    assert_equal 2, @run.items['hint']
    assert_equal 1, @run.items['undo']
    assert_equal 0, @run.stats[:puzzles]
  end

  def test_guide_pauses_the_room_and_cancels_a_drag
    frame('c6', :left)
    elapsed = @room.seconds
    key(:tab)
    frame('b4', :left_up)
    60.times { frame }
    assert_equal elapsed, @room.seconds
    key(:tab)
    assert_nil @pen.selected
    assert_equal 0, @room.session.step
    click([1071, 47])
    assert_instance_of Guide, @game.instance_variable_get(:@guide)
    key(:escape)
    assert_nil @game.instance_variable_get(:@guide)
  end

  def test_tall_screen_moves_controls_and_keeps_the_board_aligned
    click([1133, 53])
    assert @window.full
    UI.resize(x: 0, y: -42, w: 1280, h: 804)
    frame
    assert_equal 21, UI.spread
    click([1071, 12])
    assert_instance_of Guide, @game.instance_variable_get(:@guide)
    key(:escape)
    click([62, 717])
    assert @pen.drawing
    click([62, 717])
    refute @pen.drawing
    click([654, 706])
    assert_equal 1, @room.session.hints
    drag('c6', 'b4')
    assert_equal 1, @room.session.step
    key(:f11)
    refute @window.full
    UI.resize(x: 0, y: 0, w: 1280, h: 720)
    assert_equal 0, UI.spread
    assert_same @room, @game.screen
  end

  def test_exit_pauses_the_puzzle_until_canceled_or_confirmed
    drag('c6', 'b4', :right)
    elapsed = @room.seconds
    click([1200, 46])
    45.times { frame }
    assert_equal elapsed, @room.seconds
    assert_equal 0, @window.quits
    key(:escape)
    assert_equal 1, @pen.marks.length
    assert_same @room, @game.screen
    frame
    assert_operator @room.seconds, :>, elapsed
    click([1200, 46])
    click([446, 438])
    assert_equal 0, @window.quits
    key(:tab)
    click([1200, 46])
    click([832, 444])
    assert_equal 1, @window.quits
    assert_equal 0, @room.session.step
  end

  def test_exit_from_title_and_results_needs_one_click
    @game.goto(TitleScreen.new(@game))
    click([1200, 46])
    assert_equal 1, @window.quits
    Snapshot.stage(@game, %w[over])
    click([1200, 46])
    assert_equal 2, @window.quits
  end

  def test_ending_a_run_from_the_guide_requires_confirmation
    key(:tab)
    click([760, 640])
    assert_same @room, @game.screen
    key(:escape)
    key(:tab)
    click([760, 640])
    assert_same @room, @game.screen
    click([760, 640])
    assert_instance_of TitleScreen, @game.screen
    assert_nil @game.instance_variable_get(:@guide)
  end

  def test_shop_shortcuts_and_mouse_only_trade_once_per_press
    @game.enter_room(@run.build_room(:shop))
    key(:six)
    assert_equal 15, @run.gold
    click([1000, 460])
    assert_equal 30, @run.gold
    assert_equal 0, @run.items['hint']
    key(:one)
    assert_equal 5, @run.gold
    assert_equal 1, @run.items['hint']
    key(:enter)
    assert_instance_of MapScreen, @game.screen
  end

  def test_fatal_later_miss_reviews_and_retries_only_the_failed_position
    drag('c6', 'b4')
    31.times { frame }
    before = @room.session.position.fen
    5.times { drag('b4', 'c6') }
    assert @room.dying?
    PuzzleRoom::DEATH_DELAY.times { frame }
    ending = @game.screen
    assert_instance_of RunEndScreen, ending
    line = ending.instance_variable_get(:@line)
    assert_equal before, line.position.fen
    assert_equal ['Nd3+'], line.notation
    key(:right)
    assert line.at_end?
    key(:r)
    drag('b4', 'c6')
    drag('b4', 'd3')
    assert ending.instance_variable_get(:@practice).solved?
    assert @run.lost?
    assert_equal 0, @run.hp
    assert_equal 0, @run.gold
  end

  def test_right_clicking_map_pins_without_entering_and_enter_walks_one_step
    @game.back_to_map
    click([1152, 339], :right)
    assert_equal %w[c5l1], @run.route.pins
    assert_equal 0, @run.stats[:rooms]
    first = @run.route.steps.first
    key(:enter)
    assert_equal first, @run.node
    assert_equal 1, @run.stats[:rooms]
    assert_instance_of PuzzleRoom, @game.screen
    assert_equal 4, @run.route.steps.length
    @game.back_to_map
    key(:c)
    assert_empty @run.route.steps
    assert_empty @run.route.pins
  end

  def test_bundled_runs_use_fresh_puzzles_at_the_right_difficulty
    data = { 'puzzles' => ECHO, 'echoes' => ECHO, 'bundled' => true }
    6.times do |seed|
      run = Run.new(data, seed + 1)
      seen = []
      Run::FLOORS.times do |level|
        loop do
          room = run.enter(run.available.first)
          next if room[:type] == :shop
          room[:puzzles].each do |p|
            assert_equal level, p['floor']
            refute_includes seen, p['id']
            seen << p['id']
          end
          run.finish_room(room, true, 1)
          break if room[:type] == :boss
        end
        run.next_floor!
      end
      assert run.won?
    end
  end

  def test_promote_with_a_click_cancel_and_underpromote_in_both_modes
    open_room('fen' => '8/P6k/8/8/8/8/8/K7 w - - 0 1', 'color' => 'white', 'solution' => ['a7a8n'])
    drag('a7', 'a8')
    assert @pen.promotion
    key(:escape)
    assert_nil @pen.promotion
    assert_equal 0, @room.session.step
    key(:v)
    drag('a7', 'a8')
    key(:two)
    assert_equal 'R', @room.instance_variable_get(:@analysis).position[56]
    key(:v)
    drag('a7', 'a8')
    click('a5')
    assert @room.session.solved?
    assert_equal 'N', @room.session.position[56]
  end

  # Local save files and real screen input, without touching a player's run.
  class MemoryFiles
    attr_reader :files
    attr_accessor :full

    def initialize
      @files = {}
    end

    def read_file(path)
      @files[path]
    end

    def write_file(path, contents)
      @files[path] = full ? contents[0, 60] : contents
    end

    def parse_json(text)
      JSON.parse(text)
    end
  end

  def boot
    @files ||= MemoryFiles.new
    @game = Game.new({ 'puzzles' => SAMPLES }, 'sample', Stockfish.new(PuzzleEngine.new),
                     WindowControls.new(@window), @files)
    @run = @game.run
  end

  def boot_web
    @files ||= MemoryFiles.new
    data = JSON.parse(@files.read_file('data/puzzles.json') || '{}')
    data = { 'bundled' => true, 'puzzles' => ECHO } unless data['puzzles']
    @game = Game.new(data.merge('web' => true, 'echoes' => ECHO), 'web', Stockfish.new(PuzzleEngine.new),
                     WindowControls.new(@window), @files)
  end

  def answer_import(answer)
    key(:i)
    assert @game.importing
    @files.write_file('tmp/fish-web/library', answer + "\n")
    frame
    refute @game.importing
  end

  def test_import_reserves_the_only_personal_puzzle_and_keeps_paused_runs_separate
    boot_web
    answer_import('cancel')
    assert @game.data['bundled']
    answer_import(JSON.generate(username: 'knight', puzzles: [LINE]))
    assert_instance_of MapScreen, @game.screen
    frame
    boot_web
    assert_equal 'knight', @game.data['username']
    assert_instance_of MapScreen, @game.saved_screen
    answer_import(JSON.generate(username: 'bishop', puzzles: SAMPLES))
    key(:escape)
    assert_instance_of MapScreen, @game.saved_screen
    boot_web
    assert_equal 'bishop', @game.data['username']
    key(:enter)
    assert_equal 'test-line', @game.run.build_room(:ghost)[:puzzles].first['id']
    assert @game.run.build_room(:ghost)[:puzzles].first['rating']
    boot_web
    answer_import('bundled')
    assert @game.data['bundled']
    boot_web
    assert @game.data['bundled']
    assert_instance_of MapScreen, @game.saved_screen
  end

  def test_web_import_does_not_replace_a_saved_run_without_confirmation
    boot_web
    key(:enter)
    frame
    boot_web
    answer_import(JSON.generate(username: 'knight', puzzles: [LINE]))
    assert_instance_of TitleScreen, @game.screen
    assert @game.run.build_room(:ghost)[:puzzles].first['rating']
    key(:n)
    assert_instance_of MapScreen, @game.screen
    assert_equal 'test-line', @game.run.build_room(:ghost)[:puzzles].first['id']
  end

  def live_puzzle
    boot
    key(:enter)
    @run = @game.run
    open_room(LINE)
    frame
  end

  def close_and_resume
    shutdown(Struct.new(:state).new(Struct.new(:game).new(@game)))
    boot
    assert_instance_of TitleScreen, @game.screen
    refute_nil @game.saved_screen
    key(:enter)
    @game.screen
  end

  def test_browser_menu_saves_and_resumes_without_quitting_the_tab
    def @window.platform?(name)
      name == :web
    end
    live_puzzle
    drag('c6', 'b4')
    click([1200, 46])
    @files.full = true
    key(:enter)
    assert_same @room, @game.screen
    @files.full = false
    key(:enter)
    assert_instance_of TitleScreen, @game.screen
    assert_same @room, @game.saved_screen
    assert_equal 0, @window.quits
    key(:enter)
    assert_same @room, @game.screen
    assert_equal 1, @room.session.step
  end

  def test_quitting_during_a_reply_restores_the_clock_and_only_plays_it_once
    live_puzzle
    @room.debug_wrong
    key(:h)
    drag('c6', 'b4')
    elapsed = @room.seconds
    assert_equal :opponent, @room.session.status
    click([1200, 46])
    key(:enter)
    assert_equal 1, @window.quits
    boot
    key(:enter)
    room = @game.screen
    assert_equal elapsed, room.seconds
    assert_equal 1, room.session.mistakes
    assert_equal 1, @run.items['hint']
    assert_equal 0, @run.items['undo']
    assert_equal :opponent, room.session.status
    45.times { frame }
    assert_equal %w[Nb4 Qb1], room.displayed_line.notation
    assert_equal 2, room.session.step
    drag('b4', 'd3')
    assert room.finished?
    gold = @run.gold
    key(:home)
    room = close_and_resume
    assert room.finished?
    assert_equal 0, room.displayed_line.index
    key(:enter)
    assert_instance_of MapScreen, @game.screen
    assert_equal gold, @run.gold
    assert_equal 1, @run.stats[:puzzles]
  end

  def test_quit_from_guide_restores_variation_marks_and_puzzle_under_practice
    live_puzzle
    key(:h)
    drag('c6', 'b4', :right)
    key(:v)
    drag('a1', 'a2', :right)
    key(:s)
    drag('c6', 'b4')
    key(:tab)
    practice = close_and_resume
    assert_instance_of PlayOnScreen, practice
    assert_equal ['Nb4'], practice.line.notation
    42.times { frame }
    assert_equal %w[Nb4 Qb1], practice.line.notation
    assert_equal :best, practice.review.grade
    key(:e)
    practice = close_and_resume
    refute @game.engine.shown?
    key(:u)
    assert_equal 0, practice.line.index
    key(:escape)
    room = @game.screen
    assert_instance_of PuzzleRoom, room
    assert_equal [[0, 8, BoardInput::COLORS.first]], room.save_data[:input][:marks]
    key(:v)
    assert_equal [[42, 25, BoardInput::COLORS.first]], room.save_data[:input][:marks]
    assert_equal 1, room.session.hints
    assert_equal 0, room.session.step
  end

  def test_save_after_a_trade_and_at_a_boss_relic_choice
    boot
    key(:enter)
    @run = @game.run
    @run.route.toggle('c5l1')
    steps = @run.route.steps
    @game.enter_room(@run.build_room(:shop))
    key(:six)
    assert_instance_of ShopScreen, close_and_resume
    assert_equal 15, @run.gold
    assert_equal 1, @run.items['hint']
    key(:enter)
    assert_instance_of MapScreen, close_and_resume
    assert_equal steps, @run.route.steps
    @game.enter_room(@run.build_room(:boss))
    @game.screen.debug_solve
    key(:enter)
    assert_instance_of ResultScreen, close_and_resume
    refute @game.screen.ready?
    key(:one)
    relics = @run.relics.dup
    gold = @run.gold
    assert_equal 1, relics.length
    assert close_and_resume.ready?
    key(:two)
    key(:enter)
    assert_equal relics, @run.relics
    assert_equal gold, @run.gold
    assert_equal 1, @run.floor_index
    assert_equal 1, @run.stats[:floors]
  end

  def test_title_exit_does_not_replace_progress_and_starting_fresh_requires_confirmation
    live_puzzle
    key(:h)
    assert @game.save_progress
    boot
    files = @files.files.dup
    key(:n)
    key(:escape)
    click([1200, 46])
    assert_equal files, @files.files
    boot
    click([1100, 510])
    assert_instance_of TitleScreen, @game.screen
    click([1060, 510])
    assert_instance_of MapScreen, @game.screen
    assert_instance_of MapScreen, close_and_resume
    assert_equal 2, @run.items['hint']
  end

  def test_checkpoint_fallback_retry_and_intentional_discard
    live_puzzle
    key(:h)
    300.times { frame }
    @files.full = true
    key(:h)
    click([1200, 46])
    key(:enter)
    assert_equal 0, @window.quits
    other = Game.new(@game.data, 'sample', Stockfish.new(nil), WindowControls.new(@window), @files)
    assert_equal 1, other.saved_screen.session.hints
    @files.full = false
    key(:enter)
    assert_equal 1, @window.quits
    boot
    assert_equal 2, @game.saved_screen.session.hints
    key(:enter)
    key(:tab)
    2.times { click([760, 640]) }
    boot
    assert_nil @game.saved_screen
    assert_nil @game.run
  end

  def test_defeat_and_victory_clear_the_save_and_never_repeat_records
    live_puzzle
    5.times { @room.debug_wrong }
    assert close_and_resume.dying?
    PuzzleRoom::DEATH_DELAY.times { frame }
    assert_instance_of RunEndScreen, @game.screen
    boot
    assert_nil @game.saved_screen
    key(:enter)
    Run::FLOORS.times do
      @game.enter_room(@game.run.build_room(:boss))
      @game.screen.debug_solve
      key(:enter)
      key(:one)
      key(:enter)
    end
    assert_instance_of RunEndScreen, @game.screen
    assert_equal 1, @game.victories
    boot
    assert_nil @game.saved_screen
    assert_equal 1, @game.victories
    assert_operator @game.best_streak, :>, 0
  end

  def test_seeded_development_screens_do_not_overwrite_live_progress
    live_puzzle
    files = @files.files.dup
    Snapshot.stage(@game, %w[room ghost solve])
    @game.save_progress
    assert_equal files, @files.files
  end

  def test_variation_keeps_original_annotations_and_hint
    key(:h)
    drag('c6', 'b4', :right)
    key(:v)
    drag('a1', 'a2', :right)
    key(:v)
    assert_equal [[42, 25, BoardInput::COLORS.first]], @room.instance_variable_get(:@input).marks
    assert_equal 1, @room.session.hints
    drag('c6', 'b4')
    31.times { frame }
    assert_empty @room.session.hint_squares
    assert_equal 1, @run.items['hint']
  end
end
