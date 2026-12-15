# The title: a stairway into the dark, what was found in your games, and DESCEND.
class TitleScreen
  CELL = 36

  def initialize(game)
    @game = game
    @tick = 0
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(0.5)
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    render_stairs(out)
    data = @game.data
    UI.text(out, 860, 110, 'BLUNDER', 96, :gold, anchor_x: 0.5, font: UI::TITLE_FONT)
    UI.text(out, 860, 200, 'DUNGEON', 96, :gold, anchor_x: 0.5, font: UI::TITLE_FONT)
    UI.text(out, 860, 312, 'Your chess mistakes became monsters.', 32, :light, anchor_x: 0.5)
    monsters = {}
    (data['puzzles'] || []).each { |p| monsters[p['monster']] = true }
    bosses = (data['bosses'] || []).length
    [[@game.puzzle_count, 'blunders'], [monsters.length, 'monsters'], [bosses, 'bosses']].each_with_index do |(n, label), i|
      x = 660 + i * 140
      UI.text(out, x + 60, 372, n.to_s, 56, :gold, anchor_x: 0.5, font: UI::NUM_FONT)
      UI.text(out, x + 60, 428, label, 26, :dim, anchor_x: 0.5)
    end
    if @game.puzzle_count.zero?
      UI.paragraph(out, 640, 500, 'No puzzles yet. Run the miner first.', 28, :danger, 440)
      return
    end
    pulse = (@tick / 30).to_i.even?
    btn = [640, 500, 440, 80]
    hot = UI.hover?(mouse, btn)
    Sfx.play('tick', 0.4) if hot && !@was_hot
    @was_hot = hot
    UI.button(out, *btn, nil, pulse || hot ? 'DESCEND  v' : 'DESCEND', true, hot)
    UI.text(out, 860, 610, Sfx.muted? ? 'Sound off (M)' : 'M to mute', 24, :dim, anchor_x: 0.5)
    return unless UI.clicked?(mouse, btn) || kb.key_down.enter || kb.key_down.space
    Sfx.play('descend', 0.8)
    Fx.shake(5, 20)
    @game.new_run
  end

  # The stone archway and steps, after the title design.
  def render_stairs(out)
    x0 = 60
    y0 = 0
    rows = 20
    cols = 15
    rows.times do |r|
      cols.times do |c|
        dx = (c - 7).abs
        open = (r >= 8 && dx < 4) || (r == 7 && dx < 3) || (r == 6 && dx < 2) || (r == 5 && dx < 1)
        color = (r + c).even? ? :panel : '#241011'
        if open
          color = r >= 12 && (r - 12).even? ? '#3a1512' : :ink
          color = :danger if r == 10 && (c == 5 || c == 9) && (@tick / 20).to_i.odd?
          color = :danger if r == 10 && (c == 5 || c == 9) && (@tick / 20).to_i.even? && c == 5
        elsif (r == 7 && dx == 3) || (r == 6 && dx == 2) || (r == 5 && dx == 1) || (r == 8 && dx == 4)
          color = :inner
        end
        color = :gold if r == 4 && dx.zero?
        torch = c == 2 || c == 12
        color = (@tick / 8).to_i.even? ? :gold : '#ffe08a' if torch && r == 9
        color = :danger if torch && r == 10
        out << UI.rect(x0 + c * CELL, y0 + r * CELL, CELL, CELL, color)
        out << UI.rect(x0 + c * CELL, y0 + r * CELL + CELL - 3, CELL, 3, :ink, 90) unless open
      end
    end
  end
end
