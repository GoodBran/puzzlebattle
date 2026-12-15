# The end of a run: either a monster got you (the move you missed, on a
# small board) or the dungeon is cleared. Either way, your numbers.
class RunEndScreen
  def initialize(game, room, info)
    @game = game
    @run = game.run
    @room = room
    @info = info
    @board = BoardView.new(60, 226, 46)
    if (p = info[:puzzle])
      @session = PuzzleSession.new(p)
      @board.flipped = @session.player_color == 'b'
      @answer = @session.position.move_from_uci(p['solution'].first)
    end
  end

  def new_rect
    [640, 608, 380, 72]
  end

  def title_rect
    [1036, 608, 220, 72]
  end

  def tick(args)
    out = args.outputs.primitives
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    if UI.clicked?(mouse, new_rect) || kb.key_down.enter || kb.key_down.n
      @game.new_run
      return
    end
    if UI.clicked?(mouse, title_rect) || kb.key_down.t || kb.key_down.escape
      @game.goto(TitleScreen.new(@game))
      return
    end
    render(out, mouse)
  end

  def render(out, mouse)
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    @run.won? ? render_won(out) : render_lost(out)
    render_stats(out)
    UI.button(out, *new_rect, 'Ent', 'New run', true, UI.hover?(mouse, new_rect))
    UI.button(out, *title_rect, 'T', 'Title', true, UI.hover?(mouse, title_rect))
  end

  def render_lost(out)
    p = @info[:puzzle]
    foe = if @room && @room[:type] == :boss then @room[:boss][:name]
          else "The #{MONSTER_NAMES[p['monster']] || 'Ghost'}"
          end
    UI.text(out, 60, 40, "RUN OVER · FLOOR #{@run.floor_index + 1}, ROOM #{@run.stats[:rooms]}", 20, :dim)
    UI.text(out, 60, 66, "#{foe} got you", 56, :danger)
    UI.text(out, 60, 140, 'You go back to the surface, but the ghosts remember you too.', 22, :light)
    UI.text(out, 60, 196, 'THE MOVE YOU MISSED', 18, :dim)
    marks = { last: @answer ? [@answer.from, @answer.to] : [] }
    @board.render(out, @session.position, marks)
    san = @session.solution_san
    UI.panel(out, 640, 226, 616, 150, :paper, :ink, :paper_edge)
    UI.text(out, 664, 244, 'THE ANSWER', 16, :accent)
    UI.text(out, 664, 266, san.join(' '), 36, :text)
    played = @info[:played] ? "Today you tried #{@info[:played]}." : ''
    real = p['played'] ? "In your real game you played #{p['played']['san']}." : ''
    UI.paragraph(out, 664, 316, "#{real} #{played}", 18, :muted, 570, 24)
  end

  def render_won(out)
    UI.text(out, 60, 40, "ALL #{Run::FLOORS} FLOORS CLEARED", 20, :dim)
    UI.text(out, 60, 66, 'The dungeon is quiet', 56, :gold)
    UI.paragraph(out, 60, 140, 'Every boss built from your losses has fallen. Your games made them; your moves beat them. New blunders will dig new rooms.', 22, :light, 1100, 30)
    UI.text(out, 60, 300, 'BOSSES BEATEN', 18, :dim)
    @run.floors.each_with_index do |f, i|
      UI.panel(out, 60 + i * 400, 330, 380, 120, :panel, :ink, '#5f9a2e')
      UI.text(out, 84 + i * 400, 346, "FLOOR #{i + 1}", 16, :good)
      UI.paragraph(out, 84 + i * 400, 368, f[:boss][:name], 24, :light, 340, 28)
    end
  end

  def render_stats(out)
    s = @run.stats
    first = s[:puzzles] > 0 ? "#{(100.0 * s[:first_try] / s[:puzzles]).round}%" : '-'
    stats = [['ROOMS', s[:rooms].to_s], ['FLOORS', s[:floors].to_s], ['FIRST-TRY', first], ['BEST STREAK', s[:best_streak].to_s], ['GOLD', @run.gold.to_s]]
    stats.each_with_index do |(label, value), i|
      x = 640 + (i % 3) * 210
      y = @run.won? ? 470 : 410
      x = 60 + i * 200 if @run.won?
      next if !@run.won? && i > 2
      UI.panel(out, x, y, 190, 110, :panel, :ink, :edge)
      UI.text(out, x + 95, y + 14, label, 16, :dim, anchor_x: 0.5)
      UI.text(out, x + 95, y + 34, value, 52, :light, anchor_x: 0.5, font: UI::NUM_FONT)
    end
    best = s[:best]
    if best && @run.won?
      UI.text(out, 60, 600, "Best moment: the Ghost of Move #{best[:puzzle]['moveNumber']} in #{UI.clock(best[:seconds])}, first try.", 18, :dim)
    end
  end
end
