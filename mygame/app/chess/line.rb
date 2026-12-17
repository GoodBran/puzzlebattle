# A line of analysis is independent of the puzzle. Stepping back and playing
# a new move replaces only the continuation of this line.
class BoardLine
  attr_reader :index, :moves, :notation

  def initialize(position, last_move = nil)
    @positions = [position]
    @initial_move = last_move
    @moves = []
    @notation = []
    @index = 0
  end

  def position
    @positions[@index]
  end

  def save_data
    { fen: @positions.first.fen, last: @initial_move, moves: @moves.map(&:uci), index: @index }
  end

  # Replaying the moves rebuilds castling rights, repetition history, SAN
  # and both sides of the playback cursor without saving a stack of boards.
  def self.resume(saved)
    line = new(Position.from_fen(saved['fen']), saved['last'])
    saved['moves'].each do |uci|
      move = line.position.move_from_uci(uci)
      raise 'Invalid saved move' unless move
      line.play(move)
      yield line, move if block_given?
    end
    line.seek(saved['index'])
    line
  end

  def previous
    @positions[@index - 1] if @index > 0
  end

  def last_move
    return @initial_move if @index.zero?
    move = @moves[@index - 1]
    [move.from, move.to]
  end

  def play(move, san = nil)
    @moves = @moves.first(@index) << move
    @notation = @notation.first(@index) << (san || position.san(move))
    @positions = @positions.first(@index + 1) << position.play(move)
    @index += 1
  end

  def seek(index)
    @index = [[index, 0].max, @moves.length].min
  end

  def at_end?
    @index == @moves.length
  end

  def ending
    if @checked != position
      @checked = position
      @ending = position.ending
      if !@ending && @index >= 8 && position.halfmove >= 8
        key = position.repetition_key
        earliest = [0, @index - position.halfmove].max
        repeats = @positions[earliest..@index].count { |p| p.repetition_key == key }
        @ending = :repetition if repeats >= 3
      end
    end
    @ending
  end

  # Use the real move numbers, including when the line starts with Black.
  def caption(limit = 5)
    start = [@index - limit, 0].max
    words = []
    (start...@index).each do |i|
      p = @positions[i]
      words << "#{p.fullmove}." if p.turn == 'w'
      words << "#{p.fullmove}..." if p.turn == 'b' && i == start
      words << @notation[i]
    end
    words.join(' ')
  end
end
