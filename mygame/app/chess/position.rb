# Chess rules: a position, its legal moves, and moves in UCI and SAN.
# Plain Ruby that runs in DragonRuby and in CRuby (tools/test_chess.rb).
#
# Squares are 0..63 with a1 = 0, h1 = 7, a8 = 56. Pieces are FEN letters:
# uppercase is white, lowercase is black, nil is empty. Integer division is
# done with shifts, because DragonRuby's `/` can return a float.

class Move
  attr_reader :from, :to, :promo, :flag

  # flag: nil, :castle_k, :castle_q, :ep (en passant) or :double (pawn two squares)
  def initialize(from, to, promo = nil, flag = nil)
    @from = from
    @to = to
    @promo = promo
    @flag = flag
  end

  def uci
    s = Position.square_name(@from) + Position.square_name(@to)
    s += @promo.downcase if @promo
    s
  end

  def ==(other)
    other.is_a?(Move) && other.from == @from && other.to == @to && other.promo == @promo
  end

  def to_s
    uci
  end
end

class Position
  FILES = 'abcdefgh'
  KNIGHT = [[1, 2], [2, 1], [2, -1], [1, -2], [-1, -2], [-2, -1], [-2, 1], [-1, 2]]
  KING = [[1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]]
  DIAGONAL = [[1, 1], [1, -1], [-1, 1], [-1, -1]]
  STRAIGHT = [[1, 0], [-1, 0], [0, 1], [0, -1]]
  START_FEN = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'

  attr_reader :board, :turn, :castling, :ep, :halfmove, :fullmove

  def self.square_name(sq)
    FILES[sq & 7] + ((sq >> 3) + 1).to_s
  end

  def self.parse_square(name)
    return nil unless name && name.length == 2
    f = FILES.index(name[0])
    r = name[1].to_i - 1
    return nil unless f && r >= 0 && r < 8
    r * 8 + f
  end

  def self.white?(piece)
    piece && piece == piece.upcase
  end

  def self.from_fen(fen)
    p = new
    p.load_fen(fen)
    p
  end

  def initialize
    @board = Array.new(64)
    @turn = 'w'
    @castling = ''
    @ep = nil
    @halfmove = 0
    @fullmove = 1
  end

  def load_fen(fen)
    @fen = nil
    parts = fen.strip.split(' ')
    @board = Array.new(64)
    rank = 7
    file = 0
    parts[0].each_char do |c|
      if c == '/'
        rank -= 1
        file = 0
      elsif '12345678'.include?(c)
        file += c.to_i
      else
        @board[rank * 8 + file] = c
        file += 1
      end
    end
    @turn = parts[1] || 'w'
    @castling = parts[2] && parts[2] != '-' ? parts[2] : ''
    @ep = parts[3] && parts[3] != '-' ? Position.parse_square(parts[3]) : nil
    @halfmove = (parts[4] || '0').to_i
    @fullmove = (parts[5] || '1').to_i
    self
  end

  def fen
    return @fen if @fen
    rows = []
    7.downto(0) do |r|
      row = ''
      empty = 0
      8.times do |f|
        piece = @board[r * 8 + f]
        if piece
          row += empty.to_s if empty > 0
          empty = 0
          row += piece
        else
          empty += 1
        end
      end
      row += empty.to_s if empty > 0
      rows << row
    end
    @fen = [rows.join('/'), @turn, @castling.empty? ? '-' : @castling,
            @ep ? Position.square_name(@ep) : '-', @halfmove, @fullmove].join(' ')
  end

  def dup
    p = Position.new
    p.copy_from(@board, @turn, @castling, @ep, @halfmove, @fullmove)
    p
  end

  def copy_from(board, turn, castling, ep, halfmove, fullmove)
    @fen = nil
    @board = board.dup
    @turn = turn
    @castling = castling
    @ep = ep
    @halfmove = halfmove
    @fullmove = fullmove
  end

  def [](sq)
    @board[sq]
  end

  def own?(piece, color = @turn)
    piece && (color == 'w') == Position.white?(piece)
  end

  def king_square(color)
    k = color == 'w' ? 'K' : 'k'
    @board.index(k)
  end

  # Is `sq` attacked by any piece of `color`?
  def attacked?(sq, color)
    f = sq & 7
    r = sq >> 3
    white = color == 'w'
    # Pawns attack diagonally forward, so look one rank behind the square.
    pr = white ? r - 1 : r + 1
    pawn = white ? 'P' : 'p'
    [f - 1, f + 1].each do |pf|
      return true if pf >= 0 && pf < 8 && pr >= 0 && pr < 8 && @board[pr * 8 + pf] == pawn
    end
    knight = white ? 'N' : 'n'
    KNIGHT.each do |df, dr|
      nf = f + df
      nr = r + dr
      return true if nf >= 0 && nf < 8 && nr >= 0 && nr < 8 && @board[nr * 8 + nf] == knight
    end
    king = white ? 'K' : 'k'
    KING.each do |df, dr|
      nf = f + df
      nr = r + dr
      return true if nf >= 0 && nf < 8 && nr >= 0 && nr < 8 && @board[nr * 8 + nf] == king
    end
    queen = white ? 'Q' : 'q'
    [[DIAGONAL, white ? 'B' : 'b'], [STRAIGHT, white ? 'R' : 'r']].each do |dirs, slider|
      dirs.each do |df, dr|
        nf = f + df
        nr = r + dr
        while nf >= 0 && nf < 8 && nr >= 0 && nr < 8
          piece = @board[nr * 8 + nf]
          if piece
            return true if piece == slider || piece == queen
            break
          end
          nf += df
          nr += dr
        end
      end
    end
    false
  end

  def in_check?(color = @turn)
    k = king_square(color)
    k ? attacked?(k, color == 'w' ? 'b' : 'w') : false
  end

  # Moves that follow how pieces move, before checking the king is safe.
  def pseudo_moves
    moves = []
    white = @turn == 'w'
    enemy = white ? 'b' : 'w'
    64.times do |sq|
      piece = @board[sq]
      next unless own?(piece)
      f = sq & 7
      r = sq >> 3
      case piece.downcase
      when 'p'
        dir = white ? 1 : -1
        start_rank = white ? 1 : 6
        last_rank = white ? 7 : 0
        one = sq + dir * 8
        if r + dir >= 0 && r + dir < 8 && @board[one].nil?
          add_pawn_move(moves, sq, one, r + dir == last_rank)
          two = sq + dir * 16
          moves << Move.new(sq, two, nil, :double) if r == start_rank && @board[two].nil?
        end
        [-1, 1].each do |df|
          nf = f + df
          nr = r + dir
          next if nf < 0 || nf > 7 || nr < 0 || nr > 7
          to = nr * 8 + nf
          if @board[to] && own?(@board[to], enemy)
            add_pawn_move(moves, sq, to, nr == last_rank)
          elsif to == @ep
            moves << Move.new(sq, to, nil, :ep)
          end
        end
      when 'n'
        step_moves(moves, sq, f, r, KNIGHT)
      when 'k'
        step_moves(moves, sq, f, r, KING)
        castle_moves(moves, sq, enemy)
      when 'b'
        slide_moves(moves, sq, f, r, DIAGONAL)
      when 'r'
        slide_moves(moves, sq, f, r, STRAIGHT)
      when 'q'
        slide_moves(moves, sq, f, r, DIAGONAL)
        slide_moves(moves, sq, f, r, STRAIGHT)
      end
    end
    moves
  end

  def legal_moves
    color = @turn
    pseudo_moves.select do |m|
      after = play(m)
      !after.in_check?(color)
    end
  end

  def legal_moves_from(sq)
    legal_moves.select { |m| m.from == sq }
  end

  # A new position with `move` played. The move is assumed to be legal.
  def play(move)
    p = dup
    p.apply!(move)
    p
  end

  def apply!(move)
    @fen = nil
    piece = @board[move.from]
    captured = @board[move.to]
    white = Position.white?(piece)
    @board[move.to] = piece
    @board[move.from] = nil
    if move.flag == :ep
      @board[move.to + (white ? -8 : 8)] = nil
      captured = 'p'
    end
    @board[move.to] = white ? move.promo.upcase : move.promo.downcase if move.promo
    if move.flag == :castle_k
      @board[move.from + 1] = @board[move.from + 3]
      @board[move.from + 3] = nil
    elsif move.flag == :castle_q
      @board[move.from - 1] = @board[move.from - 4]
      @board[move.from - 4] = nil
    end
    # Castling rights go when a king or rook moves, or a rook is taken at home.
    [move.from, move.to].each do |sq|
      drop_rights('KQ') if sq == 4
      drop_rights('kq') if sq == 60
      drop_rights('Q') if sq == 0
      drop_rights('K') if sq == 7
      drop_rights('q') if sq == 56
      drop_rights('k') if sq == 63
    end
    @ep = move.flag == :double ? (move.from + move.to) >> 1 : nil
    @halfmove = piece.downcase == 'p' || captured ? 0 : @halfmove + 1
    @fullmove += 1 unless white
    @turn = white ? 'b' : 'w'
    self
  end

  def checkmate?
    in_check? && legal_moves.empty?
  end

  def stalemate?
    !in_check? && legal_moves.empty?
  end

  # In free play both sides automatically claim available draws.
  def ending
    return in_check? ? :mate : :stalemate if legal_moves.empty?
    return :fifty if @halfmove >= 100
    minors = []
    @board.each_with_index do |piece, sq|
      next unless piece
      case piece.downcase
      when 'p', 'r', 'q' then return nil
      when 'n' then minors << :knight
      when 'b' then minors << (((sq >> 3) + sq) & 1)
      end
    end
    return :material if minors.length <= 1 || (!minors.include?(:knight) && minors.uniq.length == 1)
    nil
  end

  def repetition_key
    parts = fen.split(' ').first(4)
    parts[3] = '-' if @ep && !legal_moves.any? { |m| m.flag == :ep }
    parts.join(' ')
  end

  # The legal move a UCI string names, or nil.
  def move_from_uci(uci)
    return nil unless uci && uci.length >= 4
    from = Position.parse_square(uci[0, 2])
    to = Position.parse_square(uci[2, 2])
    promo = uci.length > 4 ? uci[4] : nil
    legal_moves.find { |m| m.from == from && m.to == to && (m.promo.nil? ? promo.nil? : m.promo == promo) }
  end

  # Standard algebraic notation for a legal move: Nf3, exd5, O-O, e8=Q+, Rxd8#.
  def san(move)
    piece = @board[move.from]
    after = play(move)
    suffix = after.in_check? ? (after.legal_moves.empty? ? '#' : '+') : ''
    return 'O-O' + suffix if move.flag == :castle_k
    return 'O-O-O' + suffix if move.flag == :castle_q
    capture = @board[move.to] || move.flag == :ep
    to = Position.square_name(move.to)
    if piece.downcase == 'p'
      s = capture ? FILES[move.from & 7] + 'x' + to : to
      s += '=' + move.promo.upcase if move.promo
      return s + suffix
    end
    others = legal_moves.select { |m| m.to == move.to && m.from != move.from && @board[m.from] == piece }
    disambig = ''
    unless others.empty?
      same_file = others.any? { |m| (m.from & 7) == (move.from & 7) }
      same_rank = others.any? { |m| (m.from >> 3) == (move.from >> 3) }
      disambig = if !same_file
                   FILES[move.from & 7]
                 elsif !same_rank
                   ((move.from >> 3) + 1).to_s
                 else
                   Position.square_name(move.from)
                 end
    end
    piece.upcase + disambig + (capture ? 'x' : '') + to + suffix
  end

  # Counts leaf positions `depth` moves deep: the standard check of a move generator.
  def perft(depth)
    return 1 if depth == 0
    moves = legal_moves
    return moves.length if depth == 1
    moves.inject(0) { |sum, m| sum + play(m).perft(depth - 1) }
  end

  private

  def drop_rights(rights)
    kept = ''
    @castling.each_char { |c| kept += c unless rights.include?(c) }
    @castling = kept
  end

  def add_pawn_move(moves, from, to, promotes)
    if promotes
      %w[q r b n].each { |p| moves << Move.new(from, to, p) }
    else
      moves << Move.new(from, to)
    end
  end

  def step_moves(moves, sq, f, r, steps)
    steps.each do |df, dr|
      nf = f + df
      nr = r + dr
      next if nf < 0 || nf > 7 || nr < 0 || nr > 7
      to = nr * 8 + nf
      moves << Move.new(sq, to) unless own?(@board[to])
    end
  end

  def slide_moves(moves, sq, f, r, dirs)
    dirs.each do |df, dr|
      nf = f + df
      nr = r + dr
      while nf >= 0 && nf < 8 && nr >= 0 && nr < 8
        to = nr * 8 + nf
        target = @board[to]
        break if own?(target)
        moves << Move.new(sq, to)
        break if target
        nf += df
        nr += dr
      end
    end
  end

  def castle_moves(moves, sq, enemy)
    white = @turn == 'w'
    home = white ? 4 : 60
    return unless sq == home && !in_check?
    k_right = white ? 'K' : 'k'
    q_right = white ? 'Q' : 'q'
    rook = white ? 'R' : 'r'
    if @castling.include?(k_right) && @board[home + 3] == rook && @board[home + 1].nil? && @board[home + 2].nil? &&
       !attacked?(home + 1, enemy) && !attacked?(home + 2, enemy)
      moves << Move.new(home, home + 2, nil, :castle_k)
    end
    if @castling.include?(q_right) && @board[home - 4] == rook && @board[home - 1].nil? && @board[home - 2].nil? &&
       @board[home - 3].nil? && !attacked?(home - 1, enemy) && !attacked?(home - 2, enemy)
      moves << Move.new(home, home - 2, nil, :castle_q)
    end
  end
end
