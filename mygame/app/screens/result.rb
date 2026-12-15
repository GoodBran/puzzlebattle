# After a puzzle room: the ghost fades, what you earned, your real game next
# to today's answer, and (after an elite or a boss) a relic to choose.
class ResultScreen
  def initialize(game, room, gains, info)
    @game = game
    @run = game.run
    @room = room
    @gains = gains
    @info = info
    @offer = gains[:relics] || []
    @picked = nil
    @tick = 0
  end

  def relic_rect(i)
    [560 + i * 236, 400, 220, 200]
  end

  def go_rect
    [560, 624, 696, 64]
  end

  def skip_rect
    [24, 624, 300, 64]
  end

  def ready?
    @offer.empty? || @picked
  end

  def tick(args)
    @tick += 1
    out = args.outputs.primitives
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    unless @picked
      @offer.each_with_index do |id, i|
        next unless UI.clicked?(mouse, relic_rect(i)) || [kb.key_down.one, kb.key_down.two, kb.key_down.three][i]
        @picked = id
        @run.take_relic(id)
      end
      @picked = :skipped if !@offer.empty? && UI.clicked?(mouse, skip_rect)
    end
    if ready? && (UI.clicked?(mouse, go_rect) || kb.key_down.enter || kb.key_down.space)
      @game.back_to_map
      return
    end
    render(out, mouse)
  end

  def render(out, mouse)
    p = @info[:puzzle]
    type = @room[:type]
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    head = case type
           when :boss then "#{@room[:boss][:name].upcase} FALLS"
           when :shrine then 'THE SHRINE GLOWS'
           else "THE GHOST OF MOVE #{p['moveNumber']} FADES"
           end
    word = { boss: 'DEFEATED!', shrine: 'HEALED' }[type] || 'BANISHED!'
    UI.text(out, 640, 34, head, 20, :dim, anchor_x: 0.5)
    UI.text(out, 640, 58, word, 72, type == :shrine ? :good : :gold, anchor_x: 0.5)
    san = PuzzleSession.new(p).solution_san.join(' ')
    how = @info[:first_try] ? 'on the first try' : 'after a stumble'
    UI.text(out, 640, 148, "#{san} · solved in #{UI.clock(@info[:seconds])} #{how}", 22, :light, anchor_x: 0.5)
    render_gains(out)
    render_real_game(out, p, san)
    @offer.empty? ? render_next(out) : render_relics(out, mouse)
    label = if @run.won? then 'Claim your victory'
            elsif @run.state == :cleared then 'Down the stairs to the next floor'
            else 'Back to the map'
            end
    UI.button(out, *go_rect, ready? ? 'Ent' : nil, ready? ? label : 'Choose a relic first', ready?, ready? && UI.hover?(mouse, go_rect))
    if !@offer.empty? && !@picked
      UI.button(out, *skip_rect, nil, 'Take nothing', true, UI.hover?(mouse, skip_rect))
    end
  end

  def render_gains(out)
    items = [['GOLD', "+#{@gains[:gold]}", :gold], ['STREAK', "x#{@run.stats[:streak]}", :light]]
    items.insert(1, ['HEARTS', "+#{@gains[:heal]}", :danger]) if @gains[:heal] > 0
    x = 640 - items.length * 90
    items.each do |label, value, color|
      UI.panel(out, x, 196, 164, 96, :panel, :ink, :edge)
      UI.text(out, x + 82, 208, label, 16, :dim, anchor_x: 0.5)
      UI.text(out, x + 82, 226, value, 48, color, anchor_x: 0.5, font: UI::NUM_FONT)
      x += 180
    end
  end

  def render_real_game(out, p, san)
    UI.panel(out, 24, 320, 512, 280, :paper, :ink, :paper_edge)
    UI.text(out, 48, 340, 'YOUR REAL GAME', 18, :accent)
    date = (p['playedAt'] || '')[0, 10]
    UI.text(out, 48, 366, "#{date} · vs #{p['opponent']}", 22, :text)
    played = p['played'] ? p['played']['san'] : '?'
    UI.paragraph(out, 48, 404, "Move #{p['moveNumber']}: you played #{played} and went from #{pct(p['winBefore'])} to #{pct(p['winAfter'])} to win.", 20, :muted, 464, 26)
    UI.text(out, 48, 480, 'WHAT HAPPENED', 16, :accent)
    UI.text(out, 48, 500, "#{p['moveNumber']}. #{played}?", 26, :accent)
    UI.text(out, 290, 480, 'WHAT HAPPENS NOW', 16, '#3f7a1e')
    UI.text(out, 290, 500, "#{p['moveNumber']}. #{san.split(' ').first}!", 26, '#3f7a1e')
    UI.text(out, 48, 556, (p['opening'] || '').to_s, 16, :muted)
  end

  def pct(x)
    "#{(x.to_f * 100).round}%"
  end

  def render_next(out)
    UI.panel(out, 560, 320, 696, 280, :panel, :ink, :edge)
    UI.text(out, 584, 340, 'WHAT YOU CARRY', 18, :dim)
    UI.text(out, 584, 370, "#{@run.hp} of #{@run.max_hp} hearts · #{@run.gold} gold", 26, :light)
    UI.text(out, 584, 410, "Hint scrolls x#{@run.items['hint']} · Undo potions x#{@run.items['undo']}", 20, :dim)
    names = @run.relics.map { |id| RELICS[id][:name] }
    UI.paragraph(out, 584, 448, names.empty? ? 'No relics yet. Elites and bosses give them.' : "Relics: #{names.join(', ')}", 20, :dim, 640, 26)
    if @run.missed.any? && @room[:type] != :shrine
      UI.paragraph(out, 584, 530, "#{@run.missed.length} ghost#{@run.missed.length == 1 ? '' : 's'} you stumbled on will wait for you in a shrine.", 18, :locked, 640, 24)
    end
  end

  def render_relics(out, mouse)
    UI.text(out, 560, 330, @picked ? 'RELIC TAKEN' : 'CHOOSE ONE RELIC (1, 2 OR 3)', 18, :dim)
    @offer.each_with_index do |id, i|
      r = RELICS[id]
      x, y, w, h = relic_rect(i)
      chosen = @picked == id
      hot = !@picked && UI.hover?(mouse, [x, y, w, h])
      lift = chosen || hot ? -8 : 0
      dim = @picked && !chosen
      UI.panel(out, x, y + lift - 40, w, h + 40, chosen ? :gold : (dim ? :panel : :paper), :ink, chosen || dim ? nil : :paper_edge)
      out << UI.rect(x + 16, y + lift - 24, 64, 64, :ink)
      UI.sprite(out, x + 20, y + lift - 20, 56, 56, "sprites/items/#{r[:icon]}.png", a: dim ? 90 : 255)
      UI.text(out, x + 92, y + lift - 18, r[:rarity], 14, dim ? :dim : :accent)
      UI.paragraph(out, x + 92, y + lift, r[:name], 20, dim ? :dim : :text, w - 100, 22)
      UI.paragraph(out, x + 16, y + lift + 60, r[:desc], 17, dim ? :dim : :muted, w - 32, 22)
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
