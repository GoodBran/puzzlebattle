# The floor map: rooms in columns, the path you took, and the rooms you can
# walk into next. Click a lit room (or press 1-3) to enter it.
class MapScreen
  MAP_X = 340
  COL_W = 100
  MAP_Y = 230
  LANE_H = 140
  REWARDS = {
    ghost: '+20 gold', echo: '+15 gold', elite: '+45 gold and a relic', shop: 'Spend your gold',
    shrine: 'Heal 1 heart', boss: '+70 gold, a relic, heal 1'
  }

  def initialize(game)
    @game = game
    @run = game.run
    @tick = 0
  end

  def tick(args)
    @tick += 1
    out = args.outputs.primitives
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    floor = @run.floor
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    Hud.render(out, @run, floor[:name], "FLOOR #{@run.floor_index + 1} OF #{Run::FLOORS} · THEME FROM YOUR LOSSES")
    render_floors(out)
    render_map(out, floor, mouse)
    choices = @run.available
    render_choices(out, choices, mouse)
    render_legend(out)
    choices.each_with_index do |id, i|
      hit = UI.clicked?(mouse, node_rect(id)) || UI.clicked?(mouse, card_rect(i)) ||
            (i == 0 && kb.key_down.one) || (i == 1 && kb.key_down.two) || (i == 2 && kb.key_down.three)
      next unless hit
      room = @run.enter(id)
      @game.enter_room(room) if room
      return
    end
  end

  def node_xy(n)
    [MAP_X + n[:col] * COL_W, MAP_Y + n[:lane] * LANE_H]
  end

  def node_size(n)
    n[:type] == :boss ? 84 : 52
  end

  def node_rect(id)
    n = @run.node_info(id)
    x, y = node_xy(n)
    s = node_size(n)
    [x - s / 2, y - s / 2, s, s]
  end

  def card_rect(i)
    [920, 160 + i * 140, 336, 124]
  end

  def render_floors(out)
    UI.text(out, 24, 124, 'THE DUNGEON', 18, :dim)
    @run.floors.each_with_index do |f, i|
      y = 150 + i * 150
      now = i == @run.floor_index
      done = i < @run.floor_index
      UI.panel(out, 24, y, 260, 134, now ? :gold : :panel, :ink, now ? nil : (done ? '#5f9a2e' : :edge))
      label = done ? 'CLEARED' : (now ? 'NOW' : 'AHEAD')
      fg = now ? :ink : (done ? :good : :light)
      UI.text(out, 44, y + 16, "FLOOR #{i + 1} · #{label}", 18, now ? :ink : :dim)
      UI.paragraph(out, 44, y + 38, f[:name], 22, fg, 220, 26)
      UI.text(out, 44, y + 96, "Boss: #{f[:boss][:name]}", 16, now ? :ink : :dim) if i <= @run.floor_index
      UI.text(out, 44, y + 96, 'Boss: ???', 16, :dim) if i > @run.floor_index
    end
  end

  def render_map(out, floor, mouse)
    UI.panel(out, 300, 120, 600, 490, :ink, :edge, nil, false)
    UI.text(out, 324, 136, 'CHOOSE YOUR PATH', 18, :dim)
    floor[:edges].each do |a, b|
      na = @run.node_info(a)
      nb = @run.node_info(b)
      x1, y1 = node_xy(na)
      x2, y2 = node_xy(nb)
      color = if @run.edge_taken?(a, b) then :good
              elsif a == @run.node then :gold
              else :edge
              end
      UI.line(out, x1, y1, x2, y2, color, a == @run.node || @run.edge_taken?(a, b) ? 5 : 3)
    end
    floor[:nodes].each_value do |n|
      state = @run.node_state(n[:id])
      x, y, s, = node_rect(n[:id])
      t = Run::ROOM_TYPES[n[:type]]
      hot = state == :next && UI.hover?(mouse, [x, y, s, s])
      if state == :here
        out << UI.rect(x - 6, y - 6, s + 12, s + 12, :gold)
      elsif state == :next
        ring = hot || (@tick / 24).to_i.even? ? :light : :gold
        out << UI.rect(x - 4, y - 4, s + 8, s + 8, ring)
      else
        out << UI.rect(x + 4, y + 4, s, s, :ink)
      end
      out << UI.rect(x, y, s, s, :ink)
      out << UI.rect(x + 3, y + 3, s - 6, s - 6, t[:color])
      glyph = n[:type] == :boss ? 'B' : t[:glyph]
      UI.text(out, x + s / 2, y + (s - (n[:type] == :boss ? 48 : 30)) / 2, glyph, n[:type] == :boss ? 48 : 30, :ink, anchor_x: 0.5, font: UI::NUM_FONT)
      out << UI.rect(x, y, s, s, :bg, state == :skip ? 170 : 90) if state == :skip || state == :later
      if state == :here
        UI.text(out, x + s / 2, y + s + 8, 'YOU', 16, :gold, anchor_x: 0.5)
      end
    end
  end

  def render_choices(out, choices, mouse)
    UI.text(out, 920, 124, 'CHOOSE YOUR NEXT ROOM', 18, :dim)
    choices.each_with_index do |id, i|
      n = @run.node_info(id)
      t = Run::ROOM_TYPES[n[:type]]
      rect = card_rect(i)
      hot = UI.hover?(mouse, rect) || UI.hover?(mouse, node_rect(id))
      x, y, w, h = rect
      UI.panel(out, x, y, w, h, hot ? :gold : :paper, :ink, hot ? nil : :paper_edge)
      out << UI.rect(x + 16, y + 16, 44, 44, :ink)
      out << UI.rect(x + 19, y + 19, 38, 38, t[:color])
      UI.text(out, x + 38, y + 24, t[:glyph], 28, :ink, anchor_x: 0.5, font: UI::NUM_FONT)
      UI.text(out, x + 72, y + 14, "#{i + 1}", 18, :muted)
      UI.text(out, x + 90, y + 14, room_title(n), 22, :text)
      UI.paragraph(out, x + 72, y + 42, room_desc(n), 16, :muted, w - 90, 20)
      UI.text(out, x + 72, y + h - 30, REWARDS[n[:type]] || '', 16, :accent)
    end
  end

  def room_title(n)
    case n[:type]
    when :boss then @run.floor[:boss][:name]
    when :ghost, :echo
      m = MONSTER_NAMES[@run.floor[:theme]]
      n[:type] == :ghost && m ? "Ghost · #{m}" : Run::ROOM_TYPES[n[:type]][:name]
    else Run::ROOM_TYPES[n[:type]][:name]
    end
  end

  def room_desc(n)
    return @run.floor[:boss][:about] if n[:type] == :boss
    Run::ROOM_TYPES[n[:type]][:desc]
  end

  def render_legend(out)
    x = 300
    %i[ghost echo elite shop shrine boss].each do |type|
      t = Run::ROOM_TYPES[type]
      out << UI.rect(x, 630, 28, 28, :ink)
      out << UI.rect(x + 2, 632, 24, 24, t[:color])
      UI.text(out, x + 14, 632, t[:glyph], 20, :ink, anchor_x: 0.5, font: UI::NUM_FONT)
      UI.text(out, x + 36, 634, t[:name], 18, :dim)
      x += 110
    end
    UI.text(out, 24, 630, 'Click a glowing room,', 18, :dim)
    UI.text(out, 24, 654, 'or press 1, 2 or 3.', 18, :dim)
  end
end
