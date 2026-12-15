# The end of a run: either a monster got you (the move you missed, on a
# small board) or the dungeon is cleared. Either way, your numbers.
class RunEndScreen
  def initialize(game, room, info)
    @game = game
    @run = game.run
    @room = room
    @info = info
    @board = BoardView.new(60, 150, 56)
    if (p = info[:puzzle])
      @session = PuzzleSession.new(p)
      @board.flipped = @session.player_color == 'b'
      @answer = @session.position.move_from_uci(p['solution'].first)
    end
    @tick = 0
    Sfx.play('victory', 0.8) if @run.won? && !ELEVEN_MUSIC['victory']
  end

  def fireworks
    return unless @tick % 40 == 1 && @tick < 600
    x = 200 + rand(880)
    y = 120 + rand(260)
    Fx.burst(x, y, [:gold, :danger, :good, :light][rand(4)], 40, speed: 7, life: 60, size: 5, glow: true, gravity: 0.08)
    Sfx.play('coin', 0.3, 0.7 + rand * 0.6)
  end

  def new_rect
    [640, 608, 380, 72]
  end

  def title_rect
    [1036, 608, 220, 72]
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(@run.won? ? 0.6 : 0.03)
    fireworks if @run.won?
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
    UI.text(out, 60, 40, "#{foe} got you", 64, :danger, font: UI::TITLE_FONT)
    marks = { last: @answer ? [@answer.from, @answer.to] : [] }
    @board.render(out, @session.position, marks)
    san = @session.solution_san
    UI.panel(out, 600, 150, 640, 130, :paper, :ink, :paper_edge)
    UI.text(out, 624, 164, 'THE ANSWER', 24, :accent)
    UI.text(out, 624, 194, "#{san.first}!", 64, '#3f7a1e')
    UI.text(out, 900, 214, "You tried #{@info[:played]}", 30, :muted) if @info[:played]
  end

  def render_won(out)
    UI.text(out, 60, 40, 'The dungeon is quiet', 64, :gold, font: UI::TITLE_FONT)
    UI.text(out, 60, 124, "All #{Run::FLOORS} floors cleared. Every boss has fallen.", 32, :light)
    @run.floors.each_with_index do |f, i|
      x = 60 + i * 400
      UI.panel(out, x, 200, 380, 140, :panel, :ink, '#5f9a2e')
      UI.sprite(out, x + 20, 220, 72, 72, 'sprites/monsters/lich.png', a: 140)
      UI.text(out, x + 106, 226, "Floor #{i + 1}", 24, :good)
      UI.paragraph(out, x + 106, 256, f[:boss][:name], 32, :light, 250, 34)
    end
  end

  def render_stats(out)
    s = @run.stats
    first = s[:puzzles] > 0 ? "#{(100.0 * s[:first_try] / s[:puzzles]).round}%" : '-'
    stats = [['Rooms', s[:rooms].to_s], ['Floors', s[:floors].to_s], ['First try', first], ['Best streak', s[:best_streak].to_s], ['Gold', @run.gold.to_s]]
    stats.each_with_index do |(label, value), i|
      if @run.won?
        x = 60 + i * 236
        y = 380
        w = 220
      else
        next if i > 2
        x = 600 + i * 218
        y = 310
        w = 204
      end
      UI.panel(out, x, y, w, 130, :panel, :ink, :edge)
      UI.text(out, x + w / 2, y + 18, label, 26, :dim, anchor_x: 0.5)
      UI.text(out, x + w / 2, y + 48, value, 60, :light, anchor_x: 0.5, font: UI::NUM_FONT)
    end
  end
end
