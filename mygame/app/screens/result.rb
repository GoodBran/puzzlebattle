# After a puzzle room: one big word, what you earned, the move you played
# then next to the right one, and (after an elite or a boss) a relic to pick.
class ResultScreen
  def initialize(game, room, gains, info, saved = nil)
    @game = game
    @run = game.run
    @room = room
    @gains = gains
    @info = info
    @offer = gains[:relics] || []
    @picked = saved && saved['picked']
    @picked = :skipped if @picked == 'skipped'
    @tick = 0
    Sfx.play('heal', 0.6) if gains[:heal] > 0 && !saved
  end

  def save_data
    { kind: 'rewards', type: @room[:type], gains: @gains, info: @info, picked: @picked }
  end

  def relic_rect(i)
    [640 - @offer.length * 205 + 8 + i * 410, 392, 394, 200]
  end

  def go_rect
    [@offer.empty? ? 340 : 660, 620 + UI.spread, @offer.empty? ? 600 : 580, 68]
  end

  def skip_rect
    [40, 620 + UI.spread, 300, 68]
  end

  def ready?
    @offer.empty? || @picked
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(0.25)
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    unless @picked
      @offer.each_with_index do |id, i|
        next unless UI.clicked?(mouse, relic_rect(i)) || [kb.key_down.one, kb.key_down.two, kb.key_down.three][i]
        @picked = id
        @run.take_relic(id)
        x, y, w, h = relic_rect(i)
        Sfx.play('relic', 0.8)
        Fx.flash(:gold, 60, 14)
        Fx.burst(x + w / 2, y + h / 2 - 20, :gold, 50, speed: 9, life: 50, size: 6, glow: true)
        break
      end
      @picked = :skipped if !@offer.empty? && UI.clicked?(mouse, skip_rect)
    end
    if ready? && (UI.clicked?(mouse, go_rect) || kb.key_down.enter || kb.key_down.space)
      Sfx.play(@run.state == :cleared ? 'descend' : 'step', 0.7)
      @game.back_to_map
      return
    end
    render(out, mouse)
  end

  def render(out, mouse)
    p = @info[:puzzle]
    type = @room[:type]
    UI.backdrop(out, 188)
    @dy = @offer.empty? ? 90 : 0
    Hud.render(out, @run, foe_name(p))
    word = { boss: 'DEFEATED!', shrine: 'HEALED' }[type] || 'BANISHED!'
    # The word drops in large and settles, with a glow behind it.
    k = [@tick / 14.0, 1.0].min
    size = (84 + (1 - k) * 60).to_i
    glow = (Math.sin(@tick / 10.0) * 40 + 60).to_i
    y = 104 + @dy - (1 - k) * 20
    UI.text(out, 640, y, word, size + 4, type == :shrine ? :good : :danger, anchor_x: 0.5, font: UI::TITLE_FONT)
    out[-1][:a] = glow
    UI.text(out, 640, y, word, size, type == :shrine ? :good : :gold, anchor_x: 0.5, font: UI::TITLE_FONT)
    render_gains(out)
    render_moves(out, p)
    render_relics(out, mouse) unless @offer.empty?
    label = if @run.won? then 'Claim victory'
            elsif @run.state == :cleared then 'Next floor'
            else 'Back to the map'
            end
    UI.button(out, *go_rect, ready? ? 'Ent' : nil, ready? ? label : 'Pick a relic', ready?, ready? && UI.hover?(mouse, go_rect))
    if !@offer.empty? && !@picked
      UI.button(out, *skip_rect, nil, 'Skip', true, UI.hover?(mouse, skip_rect))
    end
  end

  def foe_name(p)
    return @room[:boss][:name] if @room[:type] == :boss
    return 'The Shrine' if @room[:type] == :shrine
    MONSTER_NAMES[p['monster']] || 'Ghost'
  end

  # Gold, hearts and streak as icon + number.
  def render_gains(out)
    items = [['sprites/items/coin.png', "+#{@gains[:gold]}", :gold]]
    items << ['sprites/items/heart.png', "+#{@gains[:heal]}", :danger] if @gains[:heal] > 0
    items << [nil, "x#{@run.stats[:streak]} streak", :light] if @run.stats[:streak] > 1
    widths = items.map { |path, t, _| (path ? 44 : 0) + UI.width(t, 48, UI::NUM_FONT) }
    total = widths.inject(0) { |a, b| a + b } + (items.length - 1) * 56
    x = 640 - total / 2
    items.each_with_index do |(path, t, color), i|
      if path
        UI.sprite(out, x, 216 + @dy, 36, 36, path)
        x += 44
      end
      UI.text(out, x, 204 + @dy, t, 48, color, font: UI::NUM_FONT)
      x += widths[i] - (path ? 44 : 0) + 56
    end
  end

  # What you played back then, and the move that wins.
  def render_moves(out, p)
    best = @info[:best] ||= PuzzleSession.new(p).solution_san.first.to_s
    if p['source'] == 'lichess'
      left = ['LICHESS RATING', p['rating'].to_s, :light]
    elsif p['played']
      left = ['YOU PLAYED', "#{p['played']['san']}?", :danger]
    end
    time = "#{UI.clock(@info[:seconds])} · #{@info[:first_try] ? 'first try' : 'with a stumble'}"
    if left
      card(out, 330, 276 + @dy, 300, left[0], left[1], left[2])
      UI.text(out, 640, 300 + @dy, '>', 40, :dim, anchor_x: 0.5)
      card(out, 650, 276 + @dy, 300, 'BEST MOVE', "#{best}!", :good)
    else
      card(out, 490, 276 + @dy, 300, 'BEST MOVE', "#{best}!", :good)
    end
    UI.text(out, 640, 372 + @dy, time, 28, :dim, anchor_x: 0.5) if @offer.empty?
  end

  def card(out, x, y, w, label, big, color)
    UI.panel(out, x, y, w, 76, :panel, :ink, :edge)
    UI.text(out, x + 20, y + 10, label, 20, :dim)
    UI.fit(out, x + w - 20, y + 18, big, 46, color, w - 60 - UI.width(label, 20), anchor_x: 1)
  end

  def render_relics(out, mouse)
    @offer.each_with_index do |id, i|
      r = RELICS[id]
      x, y, w, h = relic_rect(i)
      chosen = @picked == id
      hot = !@picked && UI.hover?(mouse, [x, y, w, h])
      lift = chosen || hot ? -8 : 0
      dim = @picked && !chosen
      rare = r[:rarity] == 'RARE'
      UI.panel(out, x, y + lift, w, h, chosen ? :gold : (dim ? :panel : :paper), rare && !dim ? :gold : :ink, chosen || dim ? nil : :paper_edge)
      out << UI.rect(x + 20, y + lift + 20, 80, 80, :ink)
      UI.sprite(out, x + 26, y + lift + 26, 68, 68, "sprites/items/#{r[:icon]}.png", a: dim ? 90 : 255)
      UI.text(out, x + 116, y + lift + 18, "#{i + 1}", 26, dim ? :dim : :accent)
      UI.text(out, x + 140, y + lift + 18, r[:name], 32, dim ? :dim : :text)
      UI.text(out, x + 116, y + lift + 56, rare ? 'RARE' : 'COMMON', 20, dim ? :dim : (rare ? '#b07a00' : :muted))
      UI.paragraph(out, x + 20, y + lift + 118, r[:desc], 28, dim ? :dim : :text, w - 40, 30)
    end
  end

  # For autoplay: take the first relic on offer and go on.
  def debug_finish
    if !@offer.empty? && !@picked
      @picked = @offer.first
      @run.take_relic(@picked)
    end
    @game.back_to_map
  end
end
