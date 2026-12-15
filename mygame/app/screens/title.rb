# The title: a stairway into the dark, what was found in your games, and DESCEND.
class TitleScreen
  CELL = 36

  def initialize(game)
    @game = game
    @tick = 0
  end

  def tick(args)
    @tick += 1
    out = args.outputs.primitives
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    render_stairs(out)
    data = @game.data
    UI.text(out, 860, 120, 'A CHESS ROGUELIKE MADE FROM YOUR OWN GAMES', 18, :dim, anchor_x: 0.5)
    UI.text(out, 860, 150, 'BLUNDER DUNGEON', 64, :gold, anchor_x: 0.5)
    UI.paragraph(out, 640, 250, 'Every mistake you made is waiting down there. Beat them in the dungeon so you stop making them on the board.', 22, :light, 460, 30)
    monsters = {}
    (data['puzzles'] || []).each { |p| monsters[p['monster']] = true }
    bosses = (data['bosses'] || []).length
    UI.panel(out, 640, 360, 440, 120, :panel, :ink, :edge)
    UI.text(out, 664, 376, "FROM #{@game.source.upcase}", 18, :dim)
    UI.text(out, 664, 402, "#{@game.puzzle_count} blunders", 34, :gold)
    UI.text(out, 664, 442, "#{monsters.length} monsters · #{bosses} bosses", 22, :light)
    if @game.puzzle_count.zero?
      UI.paragraph(out, 640, 520, 'No puzzles yet. Run the miner, then copy puzzles.json into mygame/data/.', 20, :danger, 440)
      return
    end
    pulse = (@tick / 30).to_i.even?
    btn = [640, 520, 440, 72]
    hot = UI.hover?(mouse, btn)
    UI.button(out, *btn, nil, pulse || hot ? 'DESCEND  v' : 'DESCEND', true, hot)
    UI.text(out, 860, 606, 'Enter or click to start a run', 18, :dim, anchor_x: 0.5)
    @game.new_run if UI.clicked?(mouse, btn) || kb.key_down.enter || kb.key_down.space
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
