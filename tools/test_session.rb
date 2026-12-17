# Puzzle session checks, headless.
# Run: ruby tools/test_session.rb
require 'minitest/autorun'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/chess/position'
require 'app/puzzles/session'

class SessionTest < Minitest::Test
  BACK_RANK = { 'fen' => '6k1/1b3ppp/2n5/8/7q/2N5/PPP2PPP/4R1K1 w - - 0 1', 'color' => 'white',
                'solution' => ['e1e8'], 'alsoAccepted' => [], 'lastMove' => 'd8h4' }.freeze
  # Black to move: ...Nb4, Qb1, ...Nd3+ from a real mined puzzle.
  LINE = { 'fen' => 'r1bqkbnr/ppp2ppp/2n1p3/8/4P3/1PN5/P1QPNPPP/R1B1KB1R b KQkq - 2 7', 'color' => 'black',
           'solution' => %w[c6b4 c2b1 b4d3], 'alsoAccepted' => [] }.freeze

  def move(session, uci)
    session.position.move_from_uci(uci)
  end

  def test_one_move_mate
    s = PuzzleSession.new(BACK_RANK)
    assert_equal 'w', s.player_color
    assert_equal :wrong, s.try(move(s, 'h2h3'))
    assert_equal 1, s.mistakes
    assert_equal :solved, s.try(move(s, 'e1e8'))
    assert s.solved?
    assert_equal ['Re8#'], s.solution_san
  end

  def test_line_with_reply
    s = PuzzleSession.new(LINE)
    assert_equal 'b', s.player_color
    assert_equal 2, s.player_moves_total
    assert_equal :correct, s.try(move(s, 'c6b4'))
    assert_equal :not_your_turn, s.try(move(s, 'c2b1'))
    reply = s.play_reply!
    assert_equal 'c2b1', reply.uci
    assert_equal :player, s.status
    assert_equal :solved, s.try(move(s, 'b4d3'))
    assert_equal %w[Nb4 Qb1 Nd3+], s.solution_san
  end

  def test_hints_show_the_piece_then_the_square
    s = PuzzleSession.new(BACK_RANK)
    assert_equal [], s.hint_squares
    assert_equal [Position.parse_square('e1')], s.hint!
    assert_equal [Position.parse_square('e1'), Position.parse_square('e8')], s.hint!
    s.hint!
    assert_equal 2, s.hints
  end

  def test_any_mate_counts_on_the_last_move
    # Two rooks, two mates in one: Ra8# and Rh8# both win though the engine kept one.
    s = PuzzleSession.new('fen' => '6k1/R7/8/8/8/8/8/1R4K1 w - - 0 1', 'color' => 'white', 'solution' => ['b1b8'])
    assert_equal :solved, s.try(move(s, 'b1b8'))
    t = PuzzleSession.new('fen' => '6k1/5ppp/8/8/8/8/8/R3R1K1 w - - 0 1', 'color' => 'white', 'solution' => ['a1a8'])
    assert_equal :solved, t.try(move(t, 'e1e8'))
  end

  def test_promotion_follows_the_solution
    s = PuzzleSession.new('fen' => '8/P6k/8/8/8/8/8/K7 w - - 0 1', 'color' => 'white', 'solution' => ['a7a8n'])
    assert_equal 'n', s.promotion_for(Position.parse_square('a7'), Position.parse_square('a8'))
    assert_equal 'q', s.promotion_for(Position.parse_square('a1'), Position.parse_square('a2'))
  end

  def test_another_winning_move_follows_its_own_line
    p = LINE.merge('alsoAccepted' => ['c6d4'], 'alternatives' => { 'c6d4' => %w[c6d4 c2d1 d4e2] })
    s = PuzzleSession.new(p)
    assert_equal :correct, s.try(move(s, 'c6d4'))
    s.play_reply!
    assert_equal 'c2d1'.slice(0, 2), Position.square_name(s.last_move[0])
    assert_equal :wrong, s.try(move(s, 'b4d3')) unless s.position.move_from_uci('b4d3').nil?
    assert_equal :solved, s.try(move(s, 'd4e2'))
    assert_equal 'Nd4', s.solution_san.first
  end

  def test_accepted_move_without_a_saved_continuation_ends_the_puzzle
    session = PuzzleSession.new(LINE.merge('alsoAccepted' => ['c6d4']))
    assert_equal :solved, session.try(move(session, 'c6d4'))
    assert_nil session.play_reply!
    assert_empty session.remaining
    assert_equal ['Nd4'], session.solution_san
  end
end
