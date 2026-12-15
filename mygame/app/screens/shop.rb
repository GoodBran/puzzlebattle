# The Pawnbroker's shop: hint scrolls, undo potions, a heart and two relics,
# restocked each floor. Click a ware to buy it; Enter or Leave goes back.
class ShopScreen
  def initialize(game, room)
    @game = game
    @run = game.run
    @stock = room[:stock]
    @note = "Buy something. Or don't."
    @note_color = :text
  end

  def card_rect(i)
    [330 + (i % 3) * 306, 116 + (i / 3).to_i * 250, 290, 234]
  end

  def leave_rect
    [40, 620, 260, 68]
  end

  def tick(args)
    out = Fx.out
    Fx.embers(0.08)
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    @stock.each_with_index do |_, i|
      buy(i) if UI.clicked?(mouse, card_rect(i))
    end
    if UI.clicked?(mouse, leave_rect) || kb.key_down.enter || kb.key_down.escape
      @game.back_to_map
      return
    end
    render(out, mouse)
  end

  def buy(i)
    item = @stock[i]
    x, y, w, h = card_rect(i)
    result = @run.buy(@stock, i)
    if result == :ok
      Sfx.play('buy', 0.7)
      Sfx.play('relic', 0.6) if item[:relic]
      Fx.burst(x + w / 2, y + 70, :gold, 26, speed: 6, life: 40, size: 6, glow: true)
      gx, gy = Hud.gold_center
      Fx.text("-#{item[:price]}", gx, gy + 30, :gold, 40)
    else
      Sfx.play('deny', 0.5)
      Fx.shake(3, 8)
    end
    @note, @note_color = {
      ok: ['Pleasure doing business.', :text], poor: ['Come back richer.', :accent],
      full: ['Your hearts are full.', :text], sold: ['Sold out.', :text]
    }[result] || [@note, @note_color]
  end

  def render(out, mouse)
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    Hud.render(out, @run, 'The Pawnbroker')
    out << UI.rect(40, 116, 260, 260, :edge)
    out << UI.rect(44, 120, 252, 252, :ink)
    bob = (Math.sin(Kernel.tick_count / 20.0) * 3).round
    UI.sprite(out, 50, 126 + bob, 240, 240, 'sprites/monsters/pawnbroker.png')
    UI.bubble(out, 40, 400, 260, @note, 30, @note_color, :up)
    @stock.each_with_index do |item, i|
      x, y, w, h = card_rect(i)
      afford = item[:price] <= @run.gold
      sold = item[:sold]
      hot = UI.hover?(mouse, [x, y, w, h]) && afford && !sold
      UI.panel(out, x, y, w, h, hot ? :gold : (sold ? :panel : :paper), :ink, hot || sold ? nil : :paper_edge)
      out << UI.rect(x + w / 2 - 44, y + 16, 88, 88, :ink)
      UI.sprite(out, x + w / 2 - 36, y + 24, 72, 72, "sprites/items/#{item[:icon]}.png", a: sold ? 80 : 255)
      UI.text(out, x + w / 2, y + 112, item[:name], 32, sold ? :dim : :text, anchor_x: 0.5)
      UI.text(out, x + w / 2, y + 148, item[:desc], 24, sold ? :dim : :muted, anchor_x: 0.5)
      if sold
        UI.text(out, x + w / 2, y + h - 48, 'SOLD', 36, :dim, anchor_x: 0.5)
      else
        pw = UI.width(item[:price].to_s, 40, UI::NUM_FONT) + 36
        px = x + w / 2 - pw / 2
        UI.sprite(out, px, y + h - 44, 28, 28, 'sprites/items/coin.png', a: afford ? 255 : 120)
        UI.text(out, px + 36, y + h - 54, item[:price].to_s, 40, afford ? :text : :accent, font: UI::NUM_FONT)
      end
    end
    UI.button(out, *leave_rect, 'Ent', 'Leave', true, UI.hover?(mouse, leave_rect))
  end
end
