# All board gestures are in chess coordinates. Drawing never calls the
# move handler, even if a button is released outside the board.
class BoardInput
  COLORS = ['#ffae21', '#62e652', '#ff454d', '#45c7ff']
  PROMOTIONS = %w[q r b n]
  attr_reader :marks, :preview, :drawing, :color, :selected, :promotion

  def initialize(board)
    @board = board
    @marks = []
    @drawing = false
    @color = 0
    deselect
  end

  def deselect
    @selected = @drag = nil
    @dests = []
    nil
  end

  def save_data
    { marks: @marks, color: @color, drawing: @drawing, promotion: @promotion }
  end

  def restore(saved)
    @marks, @color, @drawing = saved['marks'], saved['color'], saved['drawing']
    @promotion = RunSave.fields(saved['promotion']) if saved['promotion']
  end

  def cancel
    @pen = @preview = @promotion = @hover = nil
    deselect
  end

  def clear
    cancel
    @marks.clear
  end

  def toggle_drawing
    cancel
    @drawing = !@drawing
  end

  def choose_color(i)
    @color = i
  end

  def toggle(from, to, color)
    old = @marks.find { |m| m[0] == from && m[1] == to }
    @marks.delete(old) if old
    @marks << [from, to, color] unless old && old[2] == color
  end

  def select(position, sq)
    @selected = sq
    @dests = position.legal_moves_from(sq).map(&:to).uniq
  end

  def highlights
    { selected: @selected, dests: @dests, drag: @drag && @drag[:moved] ? @drag : nil,
      hover: @hover, plan: @marks, preview: @preview }
  end

  def ink(kb, from, to)
    return COLORS[1] if kb.key_down_or_held?(:shift)
    return COLORS[2] if kb.key_down_or_held?(:control)
    return COLORS[3] if kb.key_down_or_held?(:alt)
    return COLORS[@color] if @drawing
    from == to ? COLORS[2] : COLORS[0]
  end

  def draw(mouse, kb)
    button = @pen[:right] ? mouse.buttons.right : mouse.buttons.left
    held = @pen[:right] ? mouse.button_right : mouse.button_left
    return cancel unless held || button.click || button.up
    from = @pen[:from]
    to = @board.square_at(button.up || mouse)
    @preview = to ? [from, to, ink(kb, from, to)] : nil
    if button.up
      toggle(*@preview) if @preview
      Sfx.play('tick', 0.28, 1.2) if @preview
      @pen = @preview = nil
    end
  end

  def destination(position, from, to, slide)
    deselect
    if position[from].downcase == 'p' && (to < 8 || to >= 56)
      @promotion = { from: from, to: to, slide: slide, side: position.turn }
      return
    end
    [from, to, slide]
  end

  def promotion_rect(i)
    x, y = @board.square_xy(@promotion[:to])
    size = @board.size >> 3
    [x, y + (y == @board.y ? i : -i) * size, size, size]
  end

  def promote(mouse, keys)
    index = [keys.one, keys.two, keys.three, keys.four].index { |v| v }
    if mouse.buttons.left.click
      index = 4.times.find { |i| UI.clicked?(mouse, promotion_rect(i)) }
      cancel unless index
    end
    return unless index && @promotion
    p = @promotion
    @promotion = nil
    [p[:from], p[:to], p[:slide], PROMOTIONS[index]]
  end

  # Returns [from, to, slide, optional promotion] for a legal gesture. The caller
  # decides whether it belongs to a scored puzzle or a practice line.
  def update(mouse, kb, position, playable)
    keys = kb.key_down
    @hover = @board.square_at(mouse)
    if keys.escape || keys.c
      clear
      @drawing = false if keys.escape
      return
    end
    if keys.z || keys.backspace
      cancel
      @marks.pop
      return
    end
    right = mouse.buttons.right
    left = mouse.buttons.left
    if @promotion
      return cancel if right.click
      return promote(mouse, keys)
    end
    start = right.click || (@drawing && left.click)
    if start
      cancel
      sq = @board.square_at(start)
      @pen = { from: sq, right: !!right.click } if sq
    end
    if @pen
      draw(mouse, kb)
      return
    end
    return if @drawing
    if left.click
      sq = @board.square_at(left.click)
      @marks.clear if sq
      return deselect unless playable && sq
      if @selected && @dests.include?(sq)
        return destination(position, @selected, sq, true)
      elsif position.own?(position[sq])
        again = @selected == sq
        Sfx.play('pick', 0.45) unless again
        select(position, sq)
        @drag = { from: sq, start: left.click, again: again }
      else
        deselect
      end
    end
    return unless @drag
    if left.up
      to = @board.square_at(left.up)
      from = @drag[:from]
      again = @drag[:again]
      @drag = nil
      if @dests.include?(to)
        return destination(position, from, to, false)
      end
      deselect if !to || again || to != from
    elsif mouse.button_left
      @drag[:x] = mouse.x
      @drag[:y] = UI::H - mouse.y
      start = @drag[:start]
      @drag[:moved] = true if (mouse.x - start.x).abs + (mouse.y - start.y).abs > 6
    else
      deselect
    end
    nil
  end

  # The compact drawing palette also works with a trackpad or a single button.
  def draw_rect
    [@board.x - 24, 656 + UI.spread, 134, 48]
  end

  def color_rect(i)
    [@board.x + 128 + i * 51, 658 + UI.spread, 44, 44]
  end

  def undo_rect
    [@board.x + 340, 656 + UI.spread, 94, 48]
  end

  def clear_rect
    [@board.x + 434, 656 + UI.spread, 102, 48]
  end

  def palette_visible?
    @drawing || !@marks.empty?
  end

  def toolbar?(mouse, keys)
    return false if @promotion
    if keys.p || UI.clicked?(mouse, draw_rect)
      toggle_drawing
    elsif keys.b || (!palette_visible? && UI.clicked?(mouse, clear_rect))
      BoardView.next_theme
      @theme_notice = 85
    elsif palette_visible?
      i = COLORS.length.times.find { |n| UI.clicked?(mouse, color_rect(n)) }
      if i
        toggle_drawing unless @drawing
        choose_color(i)
      elsif UI.clicked?(mouse, clear_rect)
        clear
      elsif UI.clicked?(mouse, undo_rect)
        cancel
        @marks.pop
      else
        return false
      end
    else
      return false
    end
    Sfx.play('tick', 0.4)
    true
  end

  def render_toolbar(out, mouse)
    if @promotion
      out << UI.rect(@board.x, @board.y, @board.size, @board.size, :ink, 112)
      PROMOTIONS.each_with_index do |piece, i|
        x, y, w, h = promotion_rect(i)
        hot = UI.hover?(mouse, promotion_rect(i))
        out << UI.rect(x, y, w, h, hot ? :gold : :paper)
        UI.frame(out, x, y, w, h, :ink, 2)
        UI.sprite(out, x + 8, y + 8, w - 16, h - 16, "sprites/pieces/#{@promotion[:side]}#{piece}.png")
        UI.text(out, x + 4, y + 2, (i + 1).to_s, 20, :text)
      end
      UI.text(out, @board.x, 660 + UI.spread, 'Choose a piece to promote. Esc cancels.', 27, :cream)
      return
    end
    UI.button(out, *draw_rect, 'P', @drawing ? 'Done' : 'Draw', true, @drawing || UI.hover?(mouse, draw_rect))
    unless palette_visible?
      render_theme(out, mouse)
      return
    end
    COLORS.each_with_index do |color, i|
      x, y, w, h = color_rect(i)
      selected = @drawing && @color == i
      out << UI.rect(x, y, w, h, selected || UI.hover?(mouse, color_rect(i)) ? :cream : :ink)
      out << UI.rect(x + 5, y + 5, w - 10, h - 10, color)
      out << UI.rect(x + 15, y + 15, 10, 10, :ink) if selected
    end
    UI.button(out, *undo_rect, nil, 'Undo', !@marks.empty?, UI.hover?(mouse, undo_rect))
    UI.button(out, *clear_rect, nil, 'Clear', !@marks.empty?, UI.hover?(mouse, clear_rect))
  end

  # The board swatch occupies the Clear slot only when there's nothing to erase.
  def render_theme(out, mouse)
    x, y, w, h = clear_rect
    hot = UI.hover?(mouse, clear_rect)
    UI.button(out, x, y, w, h, 'B', '', true, hot)
    out << UI.rect(x + 56, y + 8, 32, 32, :ink)
    4.times do |i|
      color = BoardView.colors[i == 0 || i == 3 ? 0 : 1]
      out << UI.rect(x + 58 + (i % 2) * 14, y + 10 + (i >> 1) * 14, 14, 14, color)
    end
    @theme_notice -= 1 if @theme_notice && @theme_notice > 0
    tip = if hot || (@theme_notice && @theme_notice > 0)
            "#{BoardView.theme}    /    Change board color"
          else
            'Right-drag or right-click to draw'
          end
    UI.fit(out, @board.x + 272, 668 + UI.spread, tip, 22, :dim, 308, anchor_x: 0.5)
  end
end
