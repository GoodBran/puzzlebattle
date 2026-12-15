# Chess rule checks, headless (no engine or window).
# Run: ruby tools/test_chess.rb
require 'minitest/autorun'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/chess/position'

class ChessTest < Minitest::Test
  # Known leaf counts from the chess programming wiki's perft results.
  PERFT = [
    ['rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1', [20, 400, 8902]],
    ['r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1', [48, 2039, 97862]],
    ['8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1', [14, 191, 2812, 43238]],
    ['r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1', [6, 264, 9467]],
    ['rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8', [44, 1486, 62379]],
  ]

  def test_perft
    PERFT.each do |fen, counts|
      pos = Position.from_fen(fen)
      counts.each_with_index do |n, i|
        assert_equal n, pos.perft(i + 1), "perft #{i + 1} of #{fen}"
      end
    end
  end

  def test_fen_round_trip
    PERFT.each { |fen, _| assert_equal fen, Position.from_fen(fen).fen }
  end

  def test_uci_and_san
    pos = Position.from_fen('6k1/1b3ppp/2n5/8/7q/2N5/PPP2PPP/4R1K1 w - - 0 1')
    m = pos.move_from_uci('e1e8')
    assert_equal 'Re8#', pos.san(m)
    assert pos.play(m).checkmate?
    assert_nil pos.move_from_uci('e1e9')
    assert_nil pos.move_from_uci('a2a5')

    fork = Position.from_fen('r3k2r/ppp2ppp/8/3N4/8/8/PPP2PPP/R3K2R w KQkq - 0 1')
    assert_equal 'Nxc7+', fork.san(fork.move_from_uci('d5c7'))
    assert_equal 'O-O', fork.san(fork.move_from_uci('e1g1'))
    assert_equal 'O-O-O', fork.san(fork.move_from_uci('e1c1'))

    # Two rooks can reach the same square: the file, or else the rank, tells them apart.
    rooks = Position.from_fen('6k1/8/8/8/8/8/5K2/R6R w - - 0 1')
    assert_equal 'Rad1', rooks.san(rooks.move_from_uci('a1d1'))
    assert_equal 'Rhd1', rooks.san(rooks.move_from_uci('h1d1'))
    stacked = Position.from_fen('7k/8/8/R7/8/8/5K2/R7 w - - 0 1')
    assert_equal 'R1a3', stacked.san(stacked.move_from_uci('a1a3'))

    promo = Position.from_fen('8/P6k/8/8/8/8/8/K7 w - - 0 1')
    assert_equal 'a8=Q', promo.san(promo.move_from_uci('a7a8q'))
    assert_equal 'a8=N', promo.san(promo.move_from_uci('a7a8n'))
  end

  def test_en_passant_and_castling_rights
    pos = Position.from_fen('rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 3')
    ep = pos.move_from_uci('d4e3')
    assert_equal :ep, ep.flag
    after = pos.play(ep)
    assert_nil after[Position.parse_square('e4')]
    assert_equal 'p', after[Position.parse_square('e3')]

    rook_moved = Position.from_fen('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1').play(Move.new(0, 8))
    assert_equal 'Kkq', rook_moved.castling
  end

  def test_mate_and_stalemate
    assert Position.from_fen('7k/6Q1/6K1/8/8/8/8/8 b - - 0 1').checkmate?
    assert Position.from_fen('7k/8/6QK/8/8/8/8/8 b - - 0 1').stalemate?
  end
end
