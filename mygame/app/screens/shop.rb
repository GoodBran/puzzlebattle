class ShopScreen
  LEAVE = [40, 620, 260, 68]

  def initialize(game, room)
    @game = game
    @run = game.run
    @stock = room[:stock]
    @note = 'Short on gold? I buy scrolls.'
    @note_color = :text
    @tick = 0
  end

  def save_data
    { kind: 'shop' }
  end

  def card_rect(i)
    [330 + (i % 3) * 306, 116 + (i / 3).to_i * 250, 290, 234]
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(0.1)
    mouse = args.inputs.mouse
    keys = args.inputs.keyboard.key_down
    if UI.clicked?(mouse, UI.footer(LEAVE)) || keys.enter || keys.escape
      Sfx.play('step', 0.55)
      @game.back_to_map
      return
    end
    numbers = [keys.one, keys.two, keys.three, keys.four, keys.five, keys.six]
    @stock.each_with_index do |_, i|
      next unless numbers[i] || UI.clicked?(mouse, card_rect(i))
      buy(i)
      break
    end
    UI.backdrop(out, 164)
    Hud.render(out, @run, 'The Pawnbroker')
    UI.panel(out, 40, 116, 260, 260, :ink, :ink, :gold)
    UI.glow(out, 170, 222, 245, :ember, 116)
    bob = (Math.sin(@tick / 20.0) * 3).round
    UI.sprite(out, 58, 132 + bob, 224, 224, 'sprites/monsters/pawnbroker.png')
    UI.bubble(out, 40, 400, 260, @note, 29, @note_color, :up)
    @stock.each_with_index { |item, i| render_item(out, mouse, item, i) }
    UI.footer_button(out, mouse, LEAVE, 'Ent', 'Leave')
    UI.text(out, 340, 640 + UI.spread, 'Click an item or press its number to trade.', 28, :light)
  end

  def buy(i)
    item = @stock[i]
    x, y, w, = card_rect(i)
    result = @run.buy(@stock, i)
    if result == :ok
      Sfx.play('buy', 0.7)
      Sfx.play('relic', 0.6) if item[:relic]
      Fx.burst(x + w / 2, y + 70, :gold, 26, speed: 6, life: 40, size: 6, glow: true)
      gx, gy = Hud.gold_center
      delta = -item[:price]
      Fx.text(delta > 0 ? "+#{delta}" : delta.to_s, gx, gy + 40, :gold, 40)
    else
      Sfx.play('deny', 0.5)
    end
    @note, @note_color = {
      ok: ['Pleasure doing business.', :text], poor: ["You need #{item[:price] - @run.gold} more gold.", :accent],
      full: ['Your hearts are full.', :text], sold: ['Sold out.', :text], empty: ['No scrolls left.', :accent]
    }[result]
  end

  def render_item(out, mouse, item, i)
    x, y, w, h = card_rect(i)
    status = @run.shop_status(item)
    hot = status == :ok && UI.hover?(mouse, card_rect(i))
    y -= 5 if hot
    text = status == :ok ? :text : :light
    fill = status == :ok ? (hot ? :gold : :paper) : :panel
    edge = status == :ok ? :paper_edge : :edge
    UI.panel(out, x, y, w, h, fill, :ink, edge)
    UI.text(out, x + 18, y + 14, (i + 1).to_s, 29, text)
    out << UI.rect(x + w / 2 - 44, y + 16, 88, 88, :ink)
    UI.sprite(out, x + w / 2 - 36, y + 24, 72, 72, "sprites/items/#{item[:icon]}.png", a: status == :sold ? 80 : 255)
    UI.fit(out, x + w / 2, y + 109, item[:name], 32, text, w - 30, anchor_x: 0.5)
    UI.fit(out, x + w / 2, y + 146, item[:desc], 24, status == :ok ? :muted : :dim, w - 28, anchor_x: 0.5)
    label = { sold: 'SOLD', full: 'FULL HEALTH', empty: 'NO SCROLLS' }[status]
    if label
      UI.text(out, x + w / 2, y + h - 51, label, 29, :dim, anchor_x: 0.5)
    else
      price = item[:price] < 0 ? "+#{-item[:price]}" : item[:price].to_s
      px = x + (w - UI.width(price, 40, UI::NUM_FONT) - 36) / 2
      UI.sprite(out, px, y + h - 47, 30, 30, 'sprites/items/coin.png')
      UI.text(out, px + 36, y + h - 55, price, 40, status == :ok ? :text : :danger, font: UI::NUM_FONT)
    end
  end
end
