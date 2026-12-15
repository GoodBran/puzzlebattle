# The floor map: rooms in columns, the path you took, and the rooms you can
# walk into next. Click a glowing room (or press 1-3) to enter it; hover any
# room to see what is in it.
class MapScreen
  MAP_X = 150
  COL_W = 196
  MAP_Y = 200
  LANE_H = 150
  REWARDS = {
    ghost: '+20 gold', echo: '+15 gold', elite: '+45 gold, relic', shop: 'Buy items',
    shrine: 'Heal a heart', boss: '+70 gold, relic'
  }

  def initialize(game)
    @game = game
    @run = game.run
    @tick = 0
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(0.12)
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    floor = @run.floor
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    Hud.render(out, @run, floor[:name])
    choices = @run.available
    render_map(out, floor, mouse, choices)
    render_choices(out, choices, mouse)
    render_tooltip(out, floor, mouse)
    hover = choices.find { |id| UI.hover?(mouse, node_rect(id)) || UI.hover?(mouse, card_rect(choices.index(id))) }
    Sfx.play('tick', 0.35) if hover && hover != @hover
    @hover = hover
    choices.each_with_index do |id, i|
      hit = UI.clicked?(mouse, node_rect(id)) || UI.clicked?(mouse, card_rect(i)) ||
            (i == 0 && kb.key_down.one) || (i == 1 && kb.key_down.two) || (i == 2 && kb.key_down.three)
      next unless hit
      x, y, s, = node_rect(id)
      Fx.burst(x + s / 2, y + s / 2, :gold, 24, speed: 5, life: 30, size: 5, glow: true)
      room = @run.enter(id)
      @game.enter_room(room) if room
      return
    end
  end

  def node_xy(n)
    [MAP_X + n[:col] * COL_W, MAP_Y + n[:lane] * LANE_H]
  end

  def node_size(n)
    n[:type] == :boss ? 112 : 76
  end

  def node_rect(id)
    n = @run.node_info(id)
    x, y = node_xy(n)
    s = node_size(n)
    [x - s / 2, y - s / 2, s, s]
  end

  def card_rect(i)
    [40 + i * 410, 632, 394, 64]
  end

  ICONS = { shop: 'sprites/items/coin.png', shrine: 'sprites/items/flower.png', boss: 'sprites/monsters/lich.png' }

  def icon(n)
    return ICONS[n[:type]] if ICONS[n[:type]]
    return nil if n[:type] == :start
    "sprites/monsters/#{PuzzleRoom::MONSTER_SPRITES[@run.floor[:theme]] || 'ghost'}.png"
  end

  def render_map(out, floor, mouse, choices)
    UI.panel(out, 40, 108, 1200, 508, :ink, :edge, nil, false)
    floor[:edges].each do |a, b|
      x1, y1 = node_xy(@run.node_info(a))
      x2, y2 = node_xy(@run.node_info(b))
      color = if @run.edge_taken?(a, b) then :good
              elsif a == @run.node then :gold
              else :edge
              end
      UI.line(out, x1, y1, x2, y2, color, a == @run.node || @run.edge_taken?(a, b) ? 6 : 3)
    end
    floor[:nodes].each_value do |n|
      state = @run.node_state(n[:id])
      x, y, sz, = node_rect(n[:id])
      t = Run::ROOM_TYPES[n[:type]]
      hot = state == :next && UI.hover?(mouse, [x, y, sz, sz])
      if state == :next
        grow = hot ? 6 : ((@tick / 20).to_i.even? ? 4 : 2)
        out << UI.rect(x - grow - 2, y - grow - 2, sz + grow * 2 + 4, sz + grow * 2 + 4, hot ? :light : :gold)
      elsif state == :here
        out << UI.rect(x - 6, y - 6, sz + 12, sz + 12, :gold)
      else
        out << UI.rect(x + 5, y + 5, sz, sz, :ink)
      end
      out << UI.rect(x, y, sz, sz, n[:type] == :elite ? :gold : :ink)
      out << UI.rect(x + 4, y + 4, sz - 8, sz - 8, t[:color])
      path = icon(n)
      if path
        k = n[:type] == :boss ? 80 : 48
        UI.sprite(out, x + (sz - k) / 2, y + (sz - k) / 2, k, k, path, a: n[:type] == :echo ? 140 : 255)
      end
      out << UI.rect(x, y, sz, sz, :bg, state == :skip ? 170 : 100) if state == :skip || state == :later
      if state == :next
        i = choices.index(n[:id])
        out << UI.rect(x - 10, y - 10, 28, 28, :ink)
        UI.text(out, x + 4, y - 9, (i + 1).to_s, 26, :gold, anchor_x: 0.5)
      end
    end
    here = @run.node_info(@run.node)
    hx, hy = node_xy(here)
    bob = (Math.sin(@tick / 12.0) * 4).round
    UI.sprite(out, hx - 24, hy - 70 + bob, 48, 48, 'sprites/pieces/wp.png')
  end

  # The rooms you can walk into next, as buttons along the bottom.
  def render_choices(out, choices, mouse)
    choices.each_with_index do |id, i|
      n = @run.node_info(id)
      hot = UI.hover?(mouse, card_rect(i)) || UI.hover?(mouse, node_rect(id))
      x, y, w, h = card_rect(i)
      UI.panel(out, x, y, w, h, hot ? :gold : :paper, :ink, hot ? nil : :paper_edge)
      out << UI.rect(x + 12, y + 14, 36, 36, :ink)
      UI.text(out, x + 30, y + 16, (i + 1).to_s, 28, :gold, anchor_x: 0.5)
      UI.text(out, x + 60, y + 14, room_title(n), 30, :text)
      UI.text(out, x + w - 16, y + 16, REWARDS[n[:type]] || '', 26, :accent, anchor_x: 1)
    end
  end

  # Whatever room the mouse is over: its name and what it pays.
  def render_tooltip(out, floor, mouse)
    n = floor[:nodes].values.find { |m| m[:type] != :start && UI.hover?(mouse, node_rect(m[:id])) }
    return unless n
    x, y, sz, = node_rect(n[:id])
    title = room_title(n)
    reward = REWARDS[n[:type]] || ''
    w = [UI.width(title, 30), UI.width(reward, 24)].max + 40
    tx = [[x + sz / 2 - w / 2, 48].max, 1232 - w].min
    ty = y + sz + 14
    ty = y - 96 if ty + 80 > 612
    UI.panel(out, tx, ty, w, 80, :paper, :ink, :paper_edge)
    UI.text(out, tx + 20, ty + 10, title, 30, :text)
    UI.text(out, tx + 20, ty + 44, reward, 24, :accent)
  end

  def room_title(n)
    m = MONSTER_NAMES[@run.floor[:theme]] || 'Ghost'
    case n[:type]
    when :boss then @run.floor[:boss][:name]
    when :ghost then m
    when :echo then 'Echo'
    when :elite then "Elite #{m}"
    when :shop then 'Pawnbroker'
    else Run::ROOM_TYPES[n[:type]][:name]
    end
  end
end
