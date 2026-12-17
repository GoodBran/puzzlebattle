# The chess board on screen: squares, highlights, pieces, and turning a
# mouse position into a square. Square 0 is a1; when the player is Black the
# board is drawn from Black's side.

class BoardView
  SQ = 64
  SLIDE_FRAMES = 10
  THEMES = {
    'Walnut' => ['#efc795', '#a1634f'],
    'Moss' => ['#e3e2b6', '#6c916c'],
    'Frost' => ['#d5e4ea', '#6486a0'],
    'Plum' => ['#f6d5c9', '#966b85']
  }
  THEME_FILE = 'data/board.txt'
  @theme = 'Walnut'

  def self.theme
    @theme
  end

  def self.colors
    THEMES[@theme]
  end

  def self.load_theme
    name = $gtk.read_file(THEME_FILE)
    @theme = THEMES.key?(name) ? name : 'Walnut'
  end

  def self.theme=(name)
    return unless THEMES.key?(name) && name != @theme
    @theme = name
    $gtk.write_file(THEME_FILE, name) if $gtk
  end

  def self.next_theme
    names = THEMES.keys
    self.theme = names[(names.index(@theme) + 1) % names.length]
  end

  attr_reader :x, :y, :flipped

  def initialize(x, y, sq = SQ, preview_colors = nil)
    @x = x
    @y = y
    @sq = sq
    @unit = sq / 32.0
    @preview_colors = preview_colors
    @flipped = false
    stop
  end

  def size
    @sq * 8
  end

  def flipped=(value)
    @flipped = value
  end

  # The position has already advanced. Slide from the old position, hiding
  # both destinations during castling. When the king has been dragged to
  # its destination, only the rook still needs to slide.
  def animate(move, before, slide = true)
    stop
    from = move.from
    if move.flag == :castle_k
      @slides << [from + 3, from + 1, before[from + 3], 0]
    elsif move.flag == :castle_q
      @slides << [from - 4, from - 1, before[from - 4], 0]
    end
    return unless slide
    # Raise the king over the rook where their paths cross.
    height = if !@slides.empty? then 18
             elsif before[from].downcase == 'n' then 12
             else 5
             end
    @slides << [from, move.to, before[from], height]
    target = move.flag == :ep ? (from & 56) + (move.to & 7) : move.to
    @capture = [target, before[target]] if before[target]
  end

  def animating?
    !@slides.empty?
  end

  def sliding_to?(sq)
    @slides.any? { |slide| slide[1] == sq }
  end

  def stop
    @slides = []
    @frame = 0
    @capture = nil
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

  # Keep arrows above the pieces and square washes below them. A knight
  # arrow goes two squares on its long axis, then turns toward the target.
  def arrow(out, from, to, color, preview = false)
    x, y = center(from)
    tx, ty = center(to)
    dx = tx - x
    dy = ty - y
    bend = false
    if dx.abs == @sq * 2 && dy.abs == @sq
      x = tx
      bend = true
    elsif dy.abs == @sq * 2 && dx.abs == @sq
      y = ty
      bend = true
    end
    len = Math.sqrt((tx - x)**2 + (ty - y)**2)
    return if len.zero?
    ux = (tx - x) / len
    uy = (ty - y) / len
    # Solution arrows also land on green hint squares. Keep the perimeter
    # dark enough to distinguish their tips, especially on the Moss board.
    outline = color == :good ? 210 : 125
    [[14, 25, 19, :ink, outline], [10, 22, 15, color, preview ? 160 : 222]].each do |w, depth, radius, c, a|
      tip_x = tx - ux * (w == 14 ? 2 : 5)
      tip_y = ty - uy * (w == 14 ? 2 : 5)
      bx = tip_x - depth * ux
      by = tip_y - depth * uy
      if bend
        fx, fy = center(from)
        UI.segment(out, fx, fy, x, y, c, w, a)
        out << UI.rect(x - w / 2, y - w / 2, w, w, c, a)
      end
      UI.segment(out, x, y, bx + ux, by + uy, c, w, a)
      UI.arrowhead(out, tip_x, tip_y, ux, uy, depth, radius, c, a)
    end
  end

  def draw_board(out, position, marks)
    light_tile, dark_tile = @preview_colors || BoardView.colors
    last = marks[:last] || []
    hint = marks[:hint] || []
    check = position.in_check? && position.king_square(position.turn)
    64.times do |sq|
      sx, sy = square_xy(sq)
      light = ((sq & 7) + (sq >> 3)).odd?
      color = light ? light_tile : dark_tile
      color = light ? :hi_light : :hi_dark if last.include?(sq)
      color = light ? :hint_light : :hint_dark if hint.include?(sq)
      color = light ? :bad_light : :bad_dark if marks[:bad] == sq
      out << UI.rect(sx, sy, @sq, @sq, color)
      out << UI.rect(sx, sy, @sq, @sq, :danger, 190) if check == sq
    end
    # The frame, grain and tile bevels use a 32-pixel grid per square.
    UI.sprite(out, @x - 12 * @unit, @y - 8 * @unit, 280 * @unit, 275 * @unit, 'sprites/board/table.png')
    coords(out, marks[:hover] || marks[:selected])
    hint.each do |sq|
      sx, sy = square_xy(sq)
      UI.frame(out, sx, sy, @sq, @sq, '#25421f', 5, 210)
      UI.frame(out, sx + 1, sy + 1, @sq - 2, @sq - 2, '#e2ff8e', 2)
    end
    selected = marks[:selected]
    hover = marks[:hover]
    if selected
      sx, sy = square_xy(selected)
      out << UI.rect(sx, sy, @sq, @sq, :gold, 165) unless selected == check
      UI.sprite(out, sx, sy, @sq, @sq, 'sprites/board/focus.png')
    end
    if hover && hover != selected
      sx, sy = square_xy(hover)
      if selected && marks[:dests].include?(hover)
        out << UI.rect(sx, sy, @sq, @sq, :gold, 111)
        UI.sprite(out, sx, sy, @sq, @sq, 'sprites/board/focus.png')
      else
        UI.frame(out, sx, sy, @sq, @sq, :cream, 2, 166)
      end
    end
    (marks[:dests] || []).each do |sq|
      capture = position[sq] || (sq == position.ep && position[selected].downcase == 'p')
      path = capture ? 'sprites/board/capture.png' : 'sprites/board/move.png'
      UI.sprite(out, *square_xy(sq), @sq, @sq, path)
    end
  end

  def draw_armies(out, position, selected, drag)
    # A quick second move can pick up a piece before its slide has finished.
    stop if selected && animating?
    @frame += 1 if animating?
    stop if @frame >= SLIDE_FRAMES
    64.times do |sq|
      piece = position[sq]
      next unless piece
      next if sliding_to?(sq)
      sx, sy = square_xy(sq)
      if drag && drag[:from] == sq
        draw_piece(out, piece, sx, sy, 0, 70)
      else
        lift = sq == selected && !Fx.gentle? ? 3 : 0
        draw_piece(out, piece, sx, sy, lift)
      end
    end
    return unless animating?
    t = @frame / SLIDE_FRAMES.to_f
    progress = t * (2 - t)
    if @capture
      square, piece = @capture
      draw_piece(out, piece, *square_xy(square), 0, ((1 - progress) * 255).round)
    end
    @slides.each do |from, to, piece, height|
      fx, fy = square_xy(from)
      tx, ty = square_xy(to)
      lift = Fx.gentle? ? 0 : (Math.sin(t * Math::PI) * height).round
      draw_piece(out, piece, (fx + (tx - fx) * progress).round, (fy + (ty - fy) * progress).round, lift)
    end
  end

  def render(out, position, marks)
    draw_board(out, position, marks)
    plan = marks[:plan] || []
    preview = marks[:preview]
    (preview ? plan + [preview] : plan).each do |from, to, c|
      next if from != to
      sx, sy = square_xy(to)
      out << UI.rect(sx, sy, @sq, @sq, c, 126)
      UI.frame(out, sx + 1, sy + 1, @sq - 2, @sq - 2, c, 5)
    end
    drag = marks[:drag]
    draw_armies(out, position, marks[:selected], drag)
    plan.each { |from, to, c| arrow(out, from, to, c) unless from == to }
    arrow(out, *preview, true) if preview && preview[0] != preview[1]
    if drag
      piece = position[drag[:from]]
      draw_piece(out, piece, drag[:x] - @sq / 2, drag[:y] - @sq / 2, 6) if piece
    end
  end

  # Pin the grade to the visual top right, including when Black is below.
  # The short bounce stays inside the board frame even on a corner square.
  BADGE_SIZES = [10, 12, 15, 17, 17, 16, 16]

  def draw_badge(out, square, grade, age)
    x, y = square_xy(square)
    units = Fx.gentle? ? 15 : (BADGE_SIZES[age] || 15)
    side = (@unit * units).round
    left = (x + 28 * @unit - side * 0.5).round
    top = (y + 4 * @unit - side * 0.5).round
    UI.sprite(out, left, top, side, side, "sprites/board/grades/#{grade}.png")
  end

  def draw_piece(out, piece, sx, sy, lift = 0, alpha = 255)
    color = Position.white?(piece) ? 'w' : 'b'
    path = "sprites/pieces/#{color}#{piece.downcase}.png"
    if lift > 0
      width = (piece.downcase == 'p' ? 20 : 24) * @unit
      x = sx + (@sq - width) * 0.5
      UI.sprite(out, x, sy + 26 * @unit, width, 5 * @unit, 'sprites/board/shadow.png', a: alpha - lift * 12)
    end
    UI.sprite(out, sx, sy - lift, @sq, @sq, path, a: alpha)
  end

  def coords(out, focus)
    col, row = square_xy(focus) if focus
    8.times do |i|
      rank = @flipped ? i : 7 - i
      file = @flipped ? 7 - i : i
      x = @x + i * @sq
      y = @y + i * @sq
      color = row == y ? :gold : :dim
      UI.text(out, @x - 6 * @unit, y + 11 * @unit, (rank + 1).to_s, 10 * @unit, color, anchor_x: 0.5)
      UI.text(out, @x + size + 6 * @unit, y + 11 * @unit, (rank + 1).to_s, 10 * @unit, color, anchor_x: 0.5)
      UI.text(out, x + @sq / 2, @y + size, Position::FILES[file], 10 * @unit, col == x ? :gold : :dim, anchor_x: 0.5)
    end
  end
end
