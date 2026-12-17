# One puzzle being solved: the position, how far through the solution the
# player is, and what happened. Plain Ruby, so tools/test_session.rb runs it
# headless. A puzzle is a Hash with string keys, as the miner writes it.

class PuzzleSession
  attr_reader :puzzle, :position, :step, :status, :mistakes, :hints, :last_move

  # status: :player (your move), :opponent (their reply is due), :solved
  def initialize(puzzle)
    @puzzle = puzzle
    @position = Position.from_fen(puzzle['fen'])
    @solution = puzzle['solution'] || []
    @also = puzzle['alsoAccepted'] || []
    # Another winning first move => its whole line, so the replies follow it.
    @alternatives = puzzle['alternatives'] || {}
    @step = 0
    @status = :player
    @mistakes = 0
    @hints = 0
    @last_move = puzzle['lastMove'] ? uci_squares(puzzle['lastMove']) : nil
  end

  def player_color
    @puzzle['color'] == 'black' ? 'b' : 'w'
  end

  # Rebuild the chosen solution branch without triggering room effects.
  def restore(moves, hints, mistakes)
    moves.each do |move|
      if @status == :opponent
        raise 'Unexpected reply' unless move.uci == expected && play_reply!
      else
        raise 'Unexpected move' unless [:correct, :solved].include?(try(move))
      end
    end
    @hints, @mistakes = hints, mistakes
  end

  def expected
    @solution[@step]
  end

  def remaining
    @solution[@step..-1]
  end

  def solved?
    @status == :solved
  end

  # Player's moves in the solution, and how many of them are done.
  def player_moves_total
    (@solution.length + 1) >> 1
  end

  def player_moves_done
    (@step + 1) >> 1
  end

  # Plays the player's move if it is right. Returns :correct (a reply follows),
  # :solved, :wrong (nothing changes but the mistake count) or :not_your_turn.
  def try(move)
    return :not_your_turn unless @status == :player
    unless accepts?(move)
      @mistakes += 1
      return :wrong
    end
    switch_line(move.uci)
    advance(move)
    if @step >= @solution.length || @position.checkmate?
      @status = :solved
      return :solved
    end
    @status = :opponent
    :correct
  end

  # The opponent's reply, from the stored solution.
  def play_reply!
    return nil unless @status == :opponent
    move = @position.move_from_uci(expected)
    return nil unless move
    advance(move)
    @status = :player
    move
  end

  # First hint: the piece to move. Second: where it goes too.
  def hint!
    @hints += 1 if @status == :player && @hints < 2
    hint_squares
  end

  def hint_squares
    return [] unless @status == :player && @hints > 0 && expected
    squares = uci_squares(expected)
    @hints >= 2 ? squares : [squares[0]]
  end

  # The whole solution in SAN, from the starting position.
  def solution_san
    pos = Position.from_fen(@puzzle['fen'])
    @solution.map do |uci|
      move = pos.move_from_uci(uci)
      break [] unless move
      san = pos.san(move)
      pos = pos.play(move)
      san
    end
  end

  # The promotion piece to use when the player drops a pawn on the last rank:
  # the one the solution expects if it is this move, otherwise a queen.
  def promotion_for(from, to)
    e = expected
    if e && e.length == 5 && Position.parse_square(e[0, 2]) == from && Position.parse_square(e[2, 2]) == to
      e[4]
    else
      'q'
    end
  end

  def move_for(from, to, promo = nil)
    promo ||= promotion_for(from, to)
    @position.legal_moves_from(from).find { |m| m.to == to && (!m.promo || m.promo == promo) }
  end

  private

  def accepts?(move)
    uci = move.uci
    return true if uci == expected
    return true if @step == 0 && @also.include?(uci)
    # Any mate on the last move counts, even one the engine didn't pick.
    @step == @solution.length - 1 && @position.play(move).checkmate?
  end

  # After a different winning first move, the rest of the puzzle follows its line.
  def switch_line(uci)
    return unless @step == 0 && uci != expected
    line = @alternatives[uci]
    @solution = line && line[0] == uci ? line : [uci]
  end

  def advance(move)
    @hints = 0
    @position = @position.play(move)
    @last_move = [move.from, move.to]
    @step += 1
  end

  def uci_squares(uci)
    [Position.parse_square(uci[0, 2]), Position.parse_square(uci[2, 2])]
  end
end
