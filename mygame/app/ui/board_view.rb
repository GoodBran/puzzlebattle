# The chess board on screen: squares, highlights, pieces, and turning a
# mouse position into a square. Square 0 is a1; when the player is Black the
# board is drawn from Black's side.

class BoardView
  SQ = 60
  attr_reader :x, :y, :flipped

  def initialize(x, y, sq = SQ)
    @x = x
    @y = y
    @sq = sq
    @flipped = false
  end

  def size
    @sq * 8
  end

  def flipped=(value)
    @flipped = value
  end

  # Slides `piece` from one square to another over a few frames; the piece
  # already standing on `to` is hidden until it lands.
  def animate(from, to, piece, frames = 9)
    @anim = { from: from, to: to, piece: piece, t: 0, dur: frames }
  end

  def animating?
    !@anim.nil?
  end

  # The centre of a square, in top-left screen coordinates.
  def center(sq)
    x, y = square_xy(sq)
    [x + @sq / 2, y + @sq / 2]
  end

  # Top-left corner of a square, in top-left screen coordinates.
  def square_xy(sq)
    file = sq & 7
    rank = sq >> 3
    col = @flipped ? 7 - file : file
    row = @flipped ? rank : 7 - rank
    [@x + col * @sq, @y + row * @sq]
  end

  def square_at(point)
    return nil unless point
    px = point.x - @x
    py = (UI::H - point.y) - @y
    return nil if px < 0 || py < 0 || px >= size || py >= size
    col = px.to_i / @sq
    row = py.to_i / @sq
    col = col.to_i
    row = row.to_i
    file = @flipped ? 7 - col : col
    rank = @flipped ? row : 7 - row
    rank * 8 + file
  end

  # marks: { last: [sq, sq], hint: [sq], bad: sq, selected: sq, dests: [sq], drag: { from:, x:, y: } }
  def render(out, position, marks)
    UI.panel(out, @x - 12, @y - 12, size + 24, size + 24, :edge, :ink, :inner)
    last = marks[:last] || []
    hint = marks[:hint] || []
    64.times do |sq|
      sx, sy = square_xy(sq)
      light = ((sq & 7) + (sq >> 3)).odd?
      color = light ? :sq_light : :sq_dark
      color = light ? :hi_light : :hi_dark if last.include?(sq)
      color = light ? :hint_light : :hint_dark if hint.include?(sq)
      color = light ? :bad_light : :bad_dark if marks[:bad] == sq
      out << UI.rect(sx, sy, @sq, @sq, color)
      if marks[:selected] == sq
        out << UI.rect(sx, sy, @sq, 4, :gold)
        out << UI.rect(sx, sy + @sq - 4, @sq, 4, :gold)
        out << UI.rect(sx, sy, 4, @sq, :gold)
        out << UI.rect(sx + @sq - 4, sy, 4, @sq, :gold)
      end
    end
    coords(out)
    drag = marks[:drag]
    64.times do |sq|
      piece = position[sq]
      next unless piece
      next if drag && drag[:from] == sq
      next if @anim && @anim[:to] == sq
      sx, sy = square_xy(sq)
      draw_piece(out, piece, sx, sy)
    end
    if @anim
      @anim[:t] += 1
      k = @anim[:t] / @anim[:dur].to_f
      k = 1.0 if k > 1
      e = 1 - (1 - k) * (1 - k) * (1 - k)
      fx, fy = square_xy(@anim[:from])
      tx, ty = square_xy(@anim[:to])
      lift = (Math.sin(k * Math::PI) * 10).to_i
      draw_piece(out, @anim[:piece], fx + (tx - fx) * e, fy + (ty - fy) * e - lift)
      @anim = nil if k >= 1
    end
    (marks[:dests] || []).each do |sq|
      sx, sy = square_xy(sq)
      if position[sq]
        out << UI.rect(sx + 2, sy + 2, 10, 10, :ink, 150)
        out << UI.rect(sx + @sq - 12, sy + @sq - 12, 10, 10, :ink, 150)
      else
        out << UI.rect(sx + @sq / 2 - 6, sy + @sq / 2 - 6, 12, 12, :ink, 150)
      end
    end
    if drag
      piece = position[drag[:from]]
      draw_piece(out, piece, drag[:x] - @sq / 2, drag[:y] - @sq / 2) if piece
    end
  end

  def draw_piece(out, piece, sx, sy)
    color = Position.white?(piece) ? 'w' : 'b'
    path = "sprites/pieces/#{color}#{piece.downcase}.png"
    # 24 x 24 art at 2x is 48 px, centred in the 60 px square, with a soft
    # shadow (the same sprite in black) so it sits on the board. Smaller
    # boards scale it down to fit.
    s = @sq >= SQ ? 48 : (@sq * 0.8).to_i
    pad = ((@sq - s) / 2).to_i
    UI.sprite(out, sx + pad + 2, sy + pad + 1, s, s, path, r: 0, g: 0, b: 0, a: 70)
    UI.sprite(out, sx + pad, sy + pad - 1, s, s, path)
  end

  def coords(out)
    8.times do |i|
      rank = @flipped ? i : 7 - i
      file = @flipped ? 7 - i : i
      light_rank = ((@flipped ? 7 : 0) + rank).odd?
      UI.text(out, @x + 4, @y + i * @sq + 1, (rank + 1).to_s, 20, light_rank ? :sq_dark : :sq_light)
      file_sq = (@flipped ? 7 : 0) * 8 + file
      UI.text(out, @x + i * @sq + @sq - 12, @y + size - 21, Position::FILES[file], 20,
              ((file_sq & 7) + (file_sq >> 3)).odd? ? :sq_dark : :sq_light)
    end
  end
end
