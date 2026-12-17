# The field guide stays paused while comparing the same position across
# four boards. Hovering changes the enlarged piece strip without saving.
class BoardPicker
  BACK = [44, 632, 222, 60]
  USE = [942, 632, 294, 60]
  PIECES = %w[wp wr wn wb wq wk bp br bn bb bq bk]

  def initialize(mouse)
    @names = BoardView::THEMES.keys
    @index = @names.index(BoardView.theme)
    @position = Position.from_fen('rnbqkb1r/1p3ppp/p2p1n2/4p3/3NP3/2N1B3/PPP2PPP/R2QKB1R w KQkq e6 0 7')
    @boards = @names.each_with_index.map do |name, i|
      BoardView.new(57 + i * 304, 334, 32, BoardView::THEMES[name])
    end
    # The guide's color button overlaps the first two previews.
    @hover = preview_at(mouse)
  end

  def choice(i)
    [45 + i * 304, 256, 280, 345]
  end

  def preview_at(point)
    @names.length.times.find { |i| UI.inside?(point, *choice(i)) }
  end

  # Return true to close the picker and return to the guide.
  def tick(args)
    keys = args.inputs.keyboard.key_down
    mouse = args.inputs.mouse
    if keys.escape || UI.clicked?(mouse, UI.footer(BACK))
      Sfx.play('tick', 0.4)
      return true
    end
    old = @index
    hover = preview_at(mouse)
    @index = hover if hover && hover != @hover
    @hover = hover
    @index = (@index + 1) % @names.length if keys.right || keys.b
    @index = (@index - 1) % @names.length if keys.left
    select = [keys.one, keys.two, keys.three, keys.four].index { |pressed| pressed }
    select ||= preview_at(mouse.buttons.left.click)
    select ||= @index if keys.enter || UI.clicked?(mouse, UI.footer(USE))
    if select
      BoardView.theme = @names[select]
      Sfx.play('pick', 0.5)
      return true
    end
    Sfx.play('tick', 0.3) if @index != old
    render(Fx.out, mouse)
    false
  end

  def render(out, mouse)
    UI.backdrop(out, 168)
    Fx.embers(0.06)
    UI.text(out, 640, 14 - UI.spread, 'Choose a board', 68, :cream, font: UI::TITLE_FONT, anchor_x: 0.5)
    [280, 1000].each do |cx|
      out << UI.rect(cx - 80, 54 - UI.spread, 160, 3, :edge)
      out << UI.rect(cx - 6, 49 - UI.spread, 12, 12, :gold).merge(angle: 45)
    end
    UI.panel(out, 53, 110, 1174, 118, :inner, :ink, :gold)
    colors = BoardView::THEMES[@names[@index]]
    PIECES.each_with_index do |id, i|
      x = 64 + i * 96
      out << UI.rect(x, 121, 96, 96, colors[i % 2])
      UI.sprite(out, x, 121, 96, 96, "sprites/pieces/#{id}.png")
    end
    @boards.each_with_index do |board, i|
      x = choice(i)[0]
      color = i == @index ? :gold : :light
      out << UI.rect(x + 20, 272, 34, 34, color)
      UI.text(out, x + 37, 271, (i + 1).to_s, 32, :ink, anchor_x: 0.5)
      UI.text(out, x + 152, 267, @names[i], 41, color, anchor_x: 0.5)
      UI.frame(out, x - 6, 320, 292, 287, :gold) if i == @index
      board.render(out, @position, {})
    end
    UI.footer_button(out, mouse, BACK, 'Esc', 'Back')
    UI.text(out, 604, 644 + UI.spread, 'Click a board or press its number.', 30, :light, anchor_x: 0.5)
    UI.footer_button(out, mouse, USE, 'Ent', "Use #{@names[@index]}")
  end
end
