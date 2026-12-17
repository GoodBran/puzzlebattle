# Render real positions into DragonRuby's primitive lists without a window.
require 'minitest/autorun'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/main'

class BoardTest < Minitest::Test
  def setup
    @board = BoardView.new(48, 116)
  end

  def test_scene_and_effects_fill_the_entire_window
    original = UI.screen
    [[0, 0, 1280, 720], [0, -40, 1280, 800], [0, -42, 1280, 804],
     [-1, -40, 1281, 801], [-200, 0, 1680, 720]].each do |x, y, w, h|
      UI.resize(x: x, y: y, w: w, h: h)
      bounds = [x, y, w, h]
      out = []
      UI.backdrop(out)
      TitleScreen.new(Struct.new(:data).new({})).entrance(out)
      %w[hall entrance].each do |name|
        layer = out.find { |p| p[:path] == "sprites/scenes/#{name}.png" }
        assert_operator layer[:x], :<=, x
        assert_operator layer[:y], :<=, y
        assert_operator layer[:x] + layer[:w], :>=, x + w
        assert_operator layer[:y] + layer[:h], :>=, y + h
        assert_in_delta 16.0 / 9, layer[:w].to_f / layer[:h], 0.002
      end
      Fx.begin_frame
      Fx.fade_in(2)
      effects = []
      Fx.flush(effects)
      assert_equal bounds, effects.last.values_at(:x, :y, :w, :h)
      vignette = effects.find { |p| p[:path] == 'sprites/fx/vignette.png' }
      assert_equal bounds, vignette.values_at(:x, :y, :w, :h)
      assert_equal 512, @board.size
    end
  ensure
    Fx.reset
    UI.resize(original)
  end

  def render(position, marks = {})
    out = []
    @board.render(out, position, marks)
    out
  end

  def pieces(out)
    out.select { |p| p[:path].to_s.start_with?('sprites/pieces/') }
  end

  def sprite_at?(sprite, square)
    x, y = @board.square_xy(Position.parse_square(square))
    sprite[:x] == x && UI::H - sprite[:y] - sprite[:h] == y
  end

  def test_all_seven_badges_fit_the_board_frame_on_either_side
    assert_equal 7, Evaluation::GRADES.length
    Evaluation::GRADES.each_key do |grade|
      [false, true].each do |flip|
        @board.flipped = flip
        [0, 7, 56, 63].each do |square|
          out = []
          @board.draw_badge(out, square, grade, 4)
          badge = out.first
          assert_equal "sprites/board/grades/#{grade}.png", badge[:path]
          assert File.file?(File.expand_path("../mygame/#{badge[:path]}", __dir__))
          x, y = @board.center(square)
          assert_operator badge[:x], :>, x
          assert_operator UI::H - badge[:y], :<, y
          assert_operator badge[:x] + badge[:w], :<=, @board.x + @board.size + 24
          assert_operator UI::H - badge[:y] - badge[:h], :>=, @board.y - 16
        end
      end
    end
  end

  def test_all_pieces_fit_and_coordinates_stay_on_the_rim
    pos = Position.from_fen(Position::START_FEN)
    [false, true].each do |flipped|
      @board.flipped = flipped
      out = render(pos)
      men = pieces(out)
      assert_equal 32, men.length
      assert_equal 12, men.map { |p| p[:path] }.uniq.length
      assert men.all? { |p| p[:w] == BoardView::SQ && p[:h] == BoardView::SQ }
      assert men.any? { |p| p[:path].end_with?('wk.png') && sprite_at?(p, 'e1') }
      labels = out.select { |p| p[:text] }
      files = labels.select { |p| p[:x].between?(@board.x, @board.x + @board.size) }
      assert_equal flipped ? 'hgfedcba' : 'abcdefgh', files.map { |p| p[:text] }.join
      assert files.all? { |p| UI::H - p[:y] >= @board.y + @board.size }
      ranks = labels.select { |p| p[:x] < @board.x }
      assert_equal flipped ? '12345678' : '87654321', ranks.map { |p| p[:text] }.join
    end
  end

  def test_pieces_keep_native_pixels_and_only_cast_a_shadow_when_lifted
    pos = Position.from_fen(Position::START_FEN)
    { 32 => 1, BoardView::SQ => 0, 96 => 1 }.each do |size, quality|
      @board = BoardView.new(48, 116, size)
      out = render(pos)
      assert pieces(out).all? { |sprite| sprite[:scale_quality_enum] == quality }
      refute out.any? { |sprite| sprite[:path] == 'sprites/board/shadow.png' }
      drag = { from: Position.parse_square('e2'), x: 240, y: 300 }
      moving = render(pos, drag: drag)
      assert_equal 1, moving.count { |sprite| sprite[:path] == 'sprites/board/shadow.png' }
    end
  end

  def test_piece_pngs_match_the_playing_grid
    BoardPicker::PIECES.each do |id|
      path = File.expand_path("../mygame/sprites/pieces/#{id}.png", __dir__)
      assert_equal [BoardView::SQ, BoardView::SQ], File.binread(path, 8, 16).unpack('NN'), id
    end
  end

  def test_castling_moves_both_pieces_and_a_drag_only_slides_the_rook
    [['w', 'e1g1', 'f1'], ['b', 'e8c8', 'd8']].each do |color, uci, rook_to|
      @board.flipped = color == 'b'
      start = Position.from_fen("r3k2r/8/8/8/8/8/8/R3K2R #{color} KQkq - 0 1")
      move = start.move_from_uci(uci)
      finish = start.play(move)
      [true, false].each do |slide|
        @board.animate(move, start, slide)
        halfway = nil
        (BoardView::SLIDE_FRAMES / 2).times { halfway = pieces(render(finish)) }
        assert_equal 6, halfway.length
        king = halfway.find { |p| p[:path].end_with?("#{color}k.png") }
        assert_equal !slide, sprite_at?(king, uci[2, 2])
        refute halfway.any? { |p| sprite_at?(p, rook_to) }
        landed = nil
        (BoardView::SLIDE_FRAMES / 2).times { landed = pieces(render(finish)) }
        refute @board.animating?
        assert landed.any? { |p| p[:path].end_with?("#{color}k.png") && sprite_at?(p, uci[2, 2]) }
        assert landed.any? { |p| p[:path].end_with?("#{color}r.png") && sprite_at?(p, rook_to) }
      end
    end
  end

  def test_en_passant_marks_the_landing_and_fades_the_captured_pawn
    pos = Position.from_fen('4k3/1p6/6p1/3pP3/8/2N5/8/4K3 w - d6 0 17')
    move = pos.move_from_uci('e5d6')
    out = render(pos, selected: move.from, dests: [move.to, Position.parse_square('e6')])
    assert out.any? { |p| p[:path] == 'sprites/board/capture.png' && sprite_at?(p, 'd6') }
    assert out.any? { |p| p[:path] == 'sprites/board/move.png' && sprite_at?(p, 'e6') }
    after = pos.play(move)
    @board.animate(move, pos)
    pawn = pieces(render(after)).find { |p| sprite_at?(p, 'd5') }
    assert pawn[:a].between?(1, 254)
    BoardView::SLIDE_FRAMES.times { render(after) }
    refute pieces(render(after)).any? { |p| sprite_at?(p, 'd5') }
  end
end
