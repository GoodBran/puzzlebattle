require 'minitest/autorun'
require_relative 'stockfish'
require_relative '../mygame/app/chess/position'
require_relative '../mygame/app/chess/line'
require_relative '../mygame/app/chess/stockfish'

class StockfishTest < Minitest::Test
  class Mailbox
    attr_accessor :response
    attr_reader :requests

    def initialize
      @requests = []
    end

    def cli_arguments
      { fish: 'fish-test' }
    end

    def write_file(path, data)
      @requests << [path, data]
    end

    def read_file(path)
      @response if path == 'tmp/fish-test/response'
    end
  end

  def setup
    @io = Mailbox.new
    @engine = Stockfish.new(@io)
    @start = Position.from_fen(Position::START_FEN)
  end

  def respond(position, result)
    @io.response = "#{position.fen}\n#{result}"
    3.times { @engine.tick }
    @engine.score(position)
  end

  def test_cache_and_late_replies_use_the_whole_fen
    black = @start.play(@start.move_from_uci('e2e4'))
    4.times { assert_nil @engine.score(@start) }
    assert_nil @engine.score(black)
    assert_equal [['tmp/fish-test/request', "#{Position::START_FEN}\n"]], @io.requests
    assert_nil respond(black, '14 cp 140 e7e5')
    white_score = respond(@start, '14 cp 9 e2e4')
    assert_equal '+0.09', white_score.label
    assert_equal 14, white_score.depth
    assert_operator white_score.white, :>, 0.5
    assert_nil @engine.score(black)
    score = respond(black, '13 cp 140 e7e5')
    assert_equal '-1.40', score.label
    assert_operator score.white, :<, 0.5
    assert_same white_score, @engine.score(@start.dup)
    assert_equal 2, @io.requests.length
    # Applying a move in place must invalidate the FEN too.
    @start.apply!(@start.move_from_uci('e2e4'))
    assert_same score, @engine.score(@start)
  end

  def test_no_worker_and_unresponsive_worker
    refute Stockfish.new(nil).available?
    refute Stockfish.new(Struct.new(:cli_arguments).new({ fish: 'fish-../other' })).available?
    assert_nil @engine.score(@start)
    365.times { @engine.tick }
    refute @engine.available?
    refute @engine.shown?
    assert_nil @engine.score(@start)
  end

  def test_grading_is_relative_to_the_mover
    [@start, @start.play(@start.move_from_uci('e2e4'))].each do |position|
      white = position.turn == 'w'
      best = white ? 'e2e4' : 'e7e5'
      move = position.move_from_uci(white ? 'd2d4' : 'd7d5')
      { 10 => :excellent, 40 => :good, 75 => :inaccuracy, 150 => :mistake, 350 => :blunder }.each do |cp, label|
        @engine = Stockfish.new(@io)
        review = MoveReview.new(position, move)
        review.update(@engine)
        assert_nil review.grade
        respond(position, "14 cp 0 #{best}")
        review.update(@engine)
        respond(review.after, "14 cp #{cp} #{white ? 'e7e5' : 'd2d4'}")
        review.update(@engine)
        assert_equal label, review.grade
        assert_equal white ? 'e4' : 'e5', review.best_san
      end
    end
  end

  def test_smothered_mate_sacrifice_and_normal_capture
    p = Position.from_fen('5r1k/6pp/7N/8/2Q5/8/8/6K1 w - - 0 1')
    review = MoveReview.new(p, p.move_from_uci('c4g8'))
    review.update(@engine)
    respond(p, '14 mate 2 c4g8')
    review.update(@engine)
    respond(review.after, '14 mate -1 f8g8')
    review.update(@engine)
    assert_equal :brilliant, review.grade
    assert_equal '+M2', review.before_score.label
    assert_equal '+M1', review.after_score.label
    assert_equal 'Qg8+', review.san
    p = Position.from_fen('4k3/8/2p5/3r4/3R4/8/8/4K3 w - - 0 1')
    refute MoveReview.new(p, p.move_from_uci('d4d5')).sacrifice?
  end

  def test_terminal_boards_never_reach_stockfish
    {
      '6rk/5Npp/8/8/8/8/8/6K1 b - - 0 2' => [:mate, '1-0'],
      'k7/8/1QK5/8/8/8/8/8 b - - 0 1' => [:stalemate, 'Draw'],
      'k7/8/2K5/8/8/8/8/3B4 b - - 0 1' => [:material, 'Draw'],
      'k7/8/2K5/8/8/8/8/3R4 b - - 100 72' => [:fifty, 'Draw']
    }.each do |fen, (ending, label)|
      position = Position.from_fen(fen)
      assert_equal ending, position.ending
      assert_equal label, @engine.score(position).label
    end
    assert_empty @io.requests
  end

  def test_badge_follows_promotions_castling_and_en_passant
    [
      ['4k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a7a8n'],
      ['4k2r/8/8/8/8/8/8/4K3 b k - 0 1', 'e8g8'],
      ['4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 17', 'e5d6']
    ].each do |fen, uci|
      before = Position.from_fen(fen)
      move = before.move_from_uci(uci)
      review = MoveReview.new(before, move)
      assert_equal move.to, review.piece_square(review.after)
      assert_equal move.from, review.piece_square(before.dup)
    end

    pos = Position.from_fen('4k3/8/8/8/3p4/8/4P3/4K3 w - - 0 1')
    review = MoveReview.new(pos, pos.move_from_uci('e2e4'))
    assert review.captured_by?('d4e3')
    refute review.captured_by?('e8d8')
    assert_nil review.piece_square(review.after.play(review.after.move_from_uci('d4e3')))
  end

  def test_threefold_draw_only_counts_the_current_branch
    line = BoardLine.new(@start)
    (%w[g1f3 g8f6 f3g1 f6g8] * 2).each { |uci| line.play(line.position.move_from_uci(uci)) }
    assert_equal :repetition, line.ending
    line.seek(7)
    assert_nil line.ending
    line.play(line.position.move_from_uci('f6d5'))
    assert_nil line.ending
    pawn = @start.play(@start.move_from_uci('e2e4'))
    assert_equal pawn.repetition_key, Position.from_fen(pawn.fen.sub('e3', '-')).repetition_key
  end

  def test_installed_engine_returns_a_legal_move_and_mate_score
    command = StockfishWorker.command
    skip 'No local Stockfish' unless command
    worker = StockfishWorker.new(command)
    depth, kind, value, move = worker.analyse('6k1/1b3ppp/2n5/8/7q/2N5/PPP2PPP/4R1K1 w - - 0 23').split
    assert_operator depth.to_i, :>, 0
    assert_equal ['mate', '1', 'e1e8'], [kind, value, move]
    assert @start.move_from_uci(worker.analyse(@start.fen).split.last)
  ensure
    worker.close if worker
  end
end
