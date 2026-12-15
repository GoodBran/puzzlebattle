# The Pawnbroker's shop: hint scrolls, undo potions, a heart and two relics,
# restocked each floor. Click a ware to buy it; Enter or Leave goes back.
class ShopScreen
  def initialize(game, room)
    @game = game
    @run = game.run
    @stock = room[:stock]
    @note = 'Every coin here was earned by your own brain, and spends on your own brain. Nothing here plays the move for you.'
    @note_color = :light
  end

  def card_rect(i)
    [440 + (i % 2) * 412, 160 + (i / 2).to_i * 150, 396, 136]
  end

  def leave_rect
    [24, 600, 392, 64]
  end

  def tick(args)
    out = args.outputs.primitives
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
    case @run.buy(@stock, i)
    when :ok
      @note = "#{item[:name]}. A pleasure. Spend it wisely."
      @note_color = :good
    when :poor
      @note = "#{item[:name]} costs #{item[:price]}. You have #{@run.gold}. Come back richer."
      @note_color = :danger
    when :full
      @note = 'Your hearts are already full. Keep your gold.'
      @note_color = :dim
    when :sold
      @note = 'That one is gone.'
      @note_color = :dim
    end
  end

  def render(out, mouse)
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    Hud.render(out, @run, 'The Pawnbroker', "FLOOR #{@run.floor_index + 1} · SHOP ROOM")
    UI.panel(out, 24, 120, 392, 460, :paper, :ink, :paper_edge)
    out << UI.rect(48, 144, 160, 160, :ink)
    UI.sprite(out, 52, 148, 152, 152, 'sprites/monsters/pawnbroker.png')
    UI.text(out, 224, 150, 'PAWNBROKER', 18, :accent)
    UI.paragraph(out, 224, 176, 'Buys nothing. Sells everything.', 18, :muted, 176, 22)
    UI.paragraph(out, 48, 324, @note, 20, @note_color == :light ? :text : (@note_color == :dim ? :muted : (@note_color == :good ? '#3f7a1e' : :accent)), 344, 26)
    UI.text(out, 48, 500, 'IN YOUR BAG', 16, :muted)
    bag = "Hint scroll x#{@run.items['hint']} · Undo potion x#{@run.items['undo']}"
    UI.text(out, 48, 522, bag, 18, :text)
    relics = @run.relics.map { |id| RELICS[id][:name] }.join(', ')
    UI.paragraph(out, 48, 546, relics.empty? ? 'No relics yet' : relics, 16, :muted, 344, 20)
    UI.text(out, 440, 124, 'WARES · RESTOCKED EACH FLOOR', 18, :dim)
    UI.text(out, 1256, 118, "YOUR GOLD #{@run.gold}", 26, :gold, anchor_x: 1, font: UI::NUM_FONT)
    @stock.each_with_index do |item, i|
      x, y, w, h = card_rect(i)
      afford = item[:price] <= @run.gold
      sold = item[:sold]
      hot = UI.hover?(mouse, [x, y, w, h]) && afford && !sold
      UI.panel(out, x, y, w, h, hot ? :gold : (sold ? :panel : :paper), :ink, hot || sold ? nil : :paper_edge)
      out << UI.rect(x + 16, y + 16, 72, 72, :ink)
      UI.sprite(out, x + 22, y + 22, 60, 60, "sprites/items/#{item[:icon]}.png", a: sold ? 80 : 255)
      kind = item[:relic] ? "RELIC · #{RELICS[item[:relic]][:rarity]}" : (item[:id] == 'heart' ? 'HEALING' : 'CONSUMABLE')
      UI.text(out, x + 104, y + 14, kind, 14, sold ? :dim : :accent)
      UI.text(out, x + 104, y + 32, item[:name], 22, sold ? :dim : :text)
      UI.paragraph(out, x + 104, y + 60, item[:desc], 16, sold ? :dim : :muted, w - 120, 19)
      price = sold ? 'SOLD' : (afford ? "#{item[:price]} gold" : "Need #{item[:price] - @run.gold} more")
      UI.text(out, x + 24, y + h - 34, price, 18, sold ? :dim : (afford ? :text : :accent))
    end
    UI.button(out, *leave_rect, 'Ent', 'Leave the shop', true, UI.hover?(mouse, leave_rect))
  end
end
