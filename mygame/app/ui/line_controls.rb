# Shared playback controls for variations, solved positions and the final miss.
class LineControls
  def initialize(x, y, w)
    @x = x
    @y = y
    @w = w
  end

  def rect(i)
    [@x + @w - 176 + i * 60, @y, 56, 50]
  end

  def update(mouse, keys, line, board, input)
    target = if keys.home || UI.clicked?(mouse, rect(0)) then 0
             elsif keys.left || UI.clicked?(mouse, rect(1)) then line.index - 1
             elsif keys.right || UI.clicked?(mouse, rect(2)) then line.index + 1
             end
    return false unless target
    old = line.index
    before = line.position
    line.seek(target)
    return true if line.index == old
    input.clear
    board.stop
    if line.index == old + 1
      move = line.moves[old]
      board.animate(move, before)
    end
    Sfx.play('place', 0.35, 1.1)
    true
  end

  def render(out, mouse, line, empty_text)
    str = line.index.zero? ? empty_text : line.caption
    UI.fit(out, @x, @y + 8, str, 32, :light, @w - 190)
    ['|<', '<', '>'].each_with_index do |key, i|
      enabled = i == 2 ? !line.at_end? : line.index > 0
      UI.button(out, *rect(i), nil, key, enabled, UI.hover?(mouse, rect(i)))
    end
  end
end
