# Walking and planning are separate actions. Only lit rooms can be entered.
class MapScreen
  MAP_X = 122
  COL_W = 206
  MAP_Y = 211
  LANE_H = 128
  CLEAR = [1074, 551, 160, 50]
  FOLLOW = [854, 551, 208, 50]
  COLORS = { ghost: :danger, echo: :violet, elite: :ember, shop: :gold,
             shrine: :good, boss: :danger, start: :light }
  ICONS = { shop: 'sprites/items/coin.png', shrine: 'sprites/items/flower.png',
            echo: 'sprites/monsters/ghost.png',
            start: 'sprites/pieces/wp.png' }

  def initialize(game)
    @game = game
    @run = game.run
    @floor = @run.floor
    @route = @run.route
    @choices = @run.available
    @tick = 0
    @states = {}
    @floor[:nodes].each_key { |id| @states[id] = @run.node_state(id) }
    @preview = []
  end

  def save_data
    { kind: 'map' }
  end

  def tick(args)
    @tick += 1
    Fx.embers(0.13)
    mouse = args.inputs.mouse
    keys = args.inputs.keyboard.key_down
    left = mouse.buttons.left.click
    right = mouse.buttons.right.click
    id = room_at(left || right)
    hover = room_at(mouse)
    if keys.c || keys.escape || (!@route.steps.empty? && UI.clicked?(mouse, CLEAR))
      @route.clear
      @hover = nil
      @preview = []
    elsif id && (right || @states[id] == :later)
      pinned = @route.toggle(id)
      Sfx.play(pinned ? 'pick' : 'deny', 0.45)
      @hover = nil
    else
      i = [keys.one, keys.two, keys.three].index { |pressed| pressed }
      target = i ? @choices[i] : id
      if keys.enter || (!@route.steps.empty? && UI.clicked?(mouse, FOLLOW))
        target = @route.steps.first || (@choices.length == 1 && @choices.first)
      end
      return enter(target) if @choices.include?(target)
    end
    if hover != @hover
      Sfx.play('tick', 0.3) if hover
      @hover = hover
      @preview = hover ? @route.preview(hover) : []
    end
    out = Fx.out
    UI.backdrop(out, 166)
    Hud.render(out, @run, @floor[:name])
    render_map(out)
    render_route(out, mouse)
    render_choices(out)
  end

  def enter(id)
    room = @run.enter(id)
    @game.enter_room(room) if room
  end

  def node_xy(id)
    n = @run.node_info(id)
    [MAP_X + n[:col] * COL_W, MAP_Y + n[:lane] * LANE_H]
  end

  def node_size(id)
    @run.node_info(id)[:type] == :boss ? 108 : 74
  end

  def room_at(point)
    return nil unless point
    @choices.each_with_index { |id, i| return id if UI.inside?(point, *card_rect(i)) }
    @floor[:nodes].each_key do |id|
      x, y = node_xy(id)
      s = node_size(id)
      return id if UI.inside?(point, x - s / 2 - 6, y - s / 2 - 6, s + 12, s + 36)
    end
    nil
  end

  def card_rect(i)
    [640 - @choices.length * 204 + i * 408 + 7, 622 + UI.spread, 394, 74]
  end

  def icon(type)
    return Bestiary.boss(@floor[:boss]) if type == :boss
    ICONS[type] || Bestiary.sprite(@floor[:theme])
  end

  def reward(type)
    case type
    when :shrine then @run.relic?('mending') ? 'Heal 2 hearts' : 'Heal 1 heart'
    when :shop then 'Buy supplies'
    when :boss, :elite then "+#{@run.payout(type)} gold & relic"
    else "+#{@run.payout(type)} gold"
    end
  end

  def room_title(type)
    case type
    when :boss then @floor[:boss][:name]
    when :ghost then MONSTER_NAMES[@floor[:theme]] || 'Ghost'
    when :shop then 'Pawnbroker'
    else Run::ROOM_TYPES[type][:name]
    end
  end

  def render_map(out)
    out << UI.rect(24, 104, 1232, 508, '#100917', 128)
    UI.frame(out, 24, 104, 1232, 508, :ink, 4)
    UI.frame(out, 28, 108, 1224, 500, :edge)
    out << UI.rect(34, 114, 1212, 44, :panel)
    UI.text(out, 50, 120, 'CHOOSE A ROOM', 29, :gold)
    if @hover && @route.reachable?(@hover)
      type = @run.node_info(@hover)[:type]
      desc = type == :boss ? @floor[:boss][:about] : Run::ROOM_TYPES[type][:desc]
      UI.fit(out, 1226, 121, "#{room_title(type)}    /    #{desc}", 26, :light, 945, anchor_x: 1)
    else
      UI.fit(out, 1226, 120, "Boss    /    #{@floor[:boss][:name]}", 28, :light, 920, anchor_x: 1)
    end
    @floor[:edges].each do |a, b|
      taken = @run.edge_taken?(a, b)
      open = a == @run.node
      dim = @states[a] == :skip || @states[a] == :done
      color = taken ? :good : (open ? :gold : (dim ? :panel : :locked))
      UI.segment(out, *node_xy(a), *node_xy(b), color, taken || open ? 5 : 3)
    end
    draw_path(out, @route.steps, :teal) unless @route.steps.empty?
    draw_path(out, @preview, :cream) if !@preview.empty? && !@route.steps.include?(@hover)
    @floor[:nodes].each_key { |id| render_node(out, id) }
  end

  def draw_path(out, path, color)
    from = @run.node
    path.each do |id|
      x, y = node_xy(from)
      tx, ty = node_xy(id)
      UI.segment(out, x, y, tx, ty, :ink, 12)
      UI.segment(out, x, y, tx, ty, color, 7)
      t = (@tick % 60) / 60.0
      out << UI.rect(x + (tx - x) * t - 5, y + (ty - y) * t - 5, 10, 10, :cream)
      from = id
    end
  end

  def render_node(out, id)
    type = @run.node_info(id)[:type]
    state = @states[id]
    cx, cy = node_xy(id)
    s = node_size(id)
    x = cx - s / 2
    y = cy - s / 2
    color = COLORS[type]
    hot = @hover == id && @route.reachable?(id)
    planned = @route.steps.include?(id)
    here = state == :here
    active = state == :next
    edge = planned ? :teal : (here ? :good : (active ? :gold : color))
    if hot || active || here || planned || type == :boss
      UI.glow(out, cx, cy, s * 2.3, edge, hot ? 176 : 86)
      pulse = (Math.sin(@tick / 12.0) * 1.8).round
      pad = hot ? 8 : 4 + (active ? pulse : 0)
      UI.frame(out, x - pad, y - pad, s + pad * 2, s + pad * 2, hot ? :cream : edge, 3)
    end
    UI.panel(out, x, y, s, s, :panel, :ink, edge, false)
    out << UI.rect(x + 7, y + 7, s - 14, s - 14, color, hot ? 100 : 38)
    k = type == :boss ? 80 : 56
    bob = here || hot || type == :boss ? (Math.sin(@tick / 12.0) * 3).round : 0
    UI.sprite(out, cx - k / 2, cy - k / 2 + bob, k, k, here ? ICONS[:start] : icon(type))
    if state == :skip || state == :done
      out << UI.rect(x, y, s, s, :bg, state == :done ? 116 : 190)
    end
    if active
      out << UI.rect(x - 12, y - 6, 29, 29, :gold)
      UI.text(out, x + 2, y - 6, (@choices.index(id) + 1).to_s, 27, :ink, anchor_x: 0.5)
    end
    if @route.pins.include?(id)
      out << UI.rect(x + s - 12, y - 8, 20, 25, :ink)
      out << UI.rect(x + s - 9, y - 5, 14, 19, :teal)
      out << UI.rect(x + s - 5, y + 9, 6, 5, :ink)
    end
    label = here ? 'YOU' : (state == :done ? 'CLEARED' : Run::ROOM_TYPES[type][:name].upcase)
    c = state == :skip ? :locked : (state == :done || here ? :good : color)
    UI.text(out, cx, y + s + 8, label, 23, planned ? :teal : c, anchor_x: 0.5)
  end

  def render_route(out, mouse)
    out << UI.rect(34, 546, 1212, 58, :panel)
    if @route.steps.empty?
      UI.text(out, 52, 558, 'Click a lit room to enter. Right-click a room ahead to pin your route.', 27, :dim)
      UI.text(out, 1224, 559, 'HOVER TO PREVIEW', 24, :teal, anchor_x: 1)
    else
      names = @route.steps.map { |id| Run::ROOM_TYPES[@run.node_info(id)[:type]][:name] }
      UI.fit(out, 52, 558, "Route     #{names.join('   >   ')}", 28, :teal, 780)
      UI.button(out, *FOLLOW, 'Ent', 'Go next', true, UI.hover?(mouse, FOLLOW))
      UI.button(out, *CLEAR, 'C', 'Clear', true, UI.hover?(mouse, CLEAR))
    end
  end

  def render_choices(out)
    @choices.each_with_index do |id, i|
      type = @run.node_info(id)[:type]
      hot = @hover == id
      x, y, w, h = card_rect(i)
      y -= 4 if hot
      edge = @route.steps.first == id ? :teal : :paper_edge
      UI.panel(out, x, y, w, h, hot ? :gold : :paper, :ink, edge)
      out << UI.rect(x + 16, y + 16, 42, 42, :ink)
      UI.text(out, x + 37, y + 17, (i + 1).to_s, 36, :gold, anchor_x: 0.5)
      UI.sprite(out, x + w - 69, y + 11, 52, 52, icon(type))
      UI.fit(out, x + 74, y + 8, room_title(type), 30, :text, 250)
      UI.text(out, x + 74, y + 40, reward(type), 24, :accent)
    end
  end
end
