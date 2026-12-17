# DragonRuby client for tools/stockfish.rb. Only ask once per position, and
# never block a frame waiting for the engine. Late replies belong to their FEN.
class Stockfish
  def initialize(io)
    @io = io
    folder = io && (io.cli_arguments || {})[:fish]
    return unless folder.is_a?(String) && folder.start_with?('fish-') && !folder.include?('/') && !folder.include?('\\')
    @root = "tmp/#{folder}/"
    @scores = {}
    @show = true
  end

  def available?
    !@root.nil?
  end

  def shown?
    available? && @show
  end

  def toggle
    @show = !@show
  end

  def score(position)
    return unless available?
    fen = position.fen
    return @scores[fen] if @scores[fen]
    return if @pending
    ending = position.ending
    return remember(fen, EngineScore.terminal(position.turn, ending)) if ending
    @pending = fen
    @age = 0
    @io.write_file(@root + 'request', fen + "\n")
    nil
  end

  def tick
    return unless available? && @pending
    @age += 1
    return unless @age % 3 == 0
    reply = @io.read_file(@root + 'response')
    if reply == 'offline' || @age >= 360
      @root = nil
      return
    end
    return unless reply
    fen, data = reply.split("\n")
    return unless fen == @pending && data
    depth, kind, value, best = data.split(' ')
    return unless best && (kind == 'cp' || kind == 'mate')
    sign = fen.split(' ')[1] == 'w' ? 1 : -1
    remember(fen, EngineScore.new(kind, value.to_i * sign, best, depth.to_i))
    @pending = nil
  end

  private

  def remember(fen, score)
    @scores.delete(@scores.keys.first) if @scores.length >= 128
    @scores[fen] = score
  end
end

# Signed scores and mate distances always refer to White, even on a flipped
# board. The bar uses the same centipawn curve as miner/src/winchance.ts.
class EngineScore
  attr_reader :white, :label, :best, :depth

  def self.terminal(turn, ending)
    winner = ending == :mate ? (turn == 'w' ? -1 : 1) : 0
    new('result', winner)
  end

  def initialize(kind, value, best = nil, depth = nil)
    @best = best
    @depth = depth
    sign = value > 0 ? '+' : (value < 0 ? '-' : '')
    if kind == 'result'
      @white = (value + 1) * 0.5
      @label = value.zero? ? 'Draw' : (value > 0 ? '1-0' : '0-1')
    elsif kind == 'mate'
      @white = value > 0 ? 1.0 : 0.0
      @label = "#{sign}M#{value.abs}"
    else
      cp = [[value, -1500].max, 1500].min
      @white = 1.0 / (1.0 + Math.exp(-0.00368208 * cp))
      cents = (value.abs % 100).to_s
      @label = "#{sign}#{(value.abs / 100).to_i}.#{cents.length == 1 ? '0' : ''}#{cents}"
    end
  end
end

# A review owns the attempted position, including a rejected puzzle move.
# These are local coaching labels, independent of puzzle rewards.
class MoveReview
  VALUES = { 'p' => 1, 'n' => 3, 'b' => 3, 'r' => 5, 'q' => 9, 'k' => 100 }
  attr_reader :san, :grade, :before_score, :after_score, :best_san, :after

  def initialize(before, move, after = nil, ending = nil)
    @before = before
    @move = move
    @san = before.san(move)
    @after = after || before.play(move)
    @after_score = EngineScore.terminal(@after.turn, ending) if ending
  end

  def save_data
    { fen: @before.fen, move: @move.uci }
  end

  def self.resume(saved)
    before = Position.from_fen(saved['fen'])
    new(before, before.move_from_uci(saved['move']))
  end

  # A rejected puzzle attempt is already back at its origin. After a reply
  # the piece may still be present, including a newly promoted piece.
  def piece_square(position)
    return @move.from if position.fen == @before.fen
    @move.to if position[@move.to] == @after[@move.to]
  end

  def captured_by?(uci)
    to = Position.parse_square(uci[2, 2])
    return true if to == @move.to
    # A double pawn push can be taken on a different square.
    return false unless @move.flag == :double && to == @after.ep
    @after[Position.parse_square(uci[0, 2])] == (@after.turn == 'w' ? 'P' : 'p')
  end

  def update(engine)
    return if @grade
    @before_score ||= engine.score(@before)
    @after_score ||= engine.score(@after)
    return unless @before_score && @after_score
    best = @before_score.best && @before.move_from_uci(@before_score.best)
    @best_san = @before.san(best) if best
    direction = @before.turn == 'w' ? 1 : -1
    loss = (@before_score.white - @after_score.white) * direction
    holding = (@after_score.white - 0.5) * direction >= -0.02
    if (best == @move && loss < 0.05) || @san.end_with?('#')
      @grade = holding && loss < 0.02 && sacrifice? ? :brilliant : :best
    elsif loss >= 0.20
      @grade = :blunder
    elsif loss >= 0.10
      @grade = :mistake
    elsif loss >= 0.05
      @grade = :inaccuracy
    elsif loss >= 0.02
      @grade = :good
    else
      @grade = :excellent
    end
  end

  # The opponent must be able to take the offered piece legally and come
  # out at least two points ahead, even allowing an immediate recapture.
  def sacrifice?
    piece = @before[@move.from].downcase
    return false if piece == 'k' || piece == 'p' || @before.legal_moves.length == 1
    taken = @before[@move.to]
    cost = VALUES[piece] - (taken ? VALUES[taken.downcase] : 0)
    return false if cost < 2
    @after.legal_moves.any? do |reply|
      next false unless reply.to == @move.to
      taken_back = @after.play(reply).legal_moves.any? { |m| m.to == reply.to }
      cost - (taken_back ? VALUES[@after[reply.from].downcase] : 0) >= 2
    end
  end
end
