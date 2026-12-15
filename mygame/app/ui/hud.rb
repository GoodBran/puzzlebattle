# The run's status strip: hearts, gold, items and relics. Drawn at the top
# of the map and room screens.
module Hud
  def self.render(out, run, title, subtitle, x = 24, y = 20, w = 1232)
    UI.panel(out, x, y, w, 80, :panel, :ink, :edge)
    UI.text(out, x + 24, y + 14, subtitle, 18, :dim)
    UI.text(out, x + 24, y + 32, title, 34, :gold)
    hx = x + w - 600
    UI.text(out, hx, y + 14, 'HP', 18, :dim)
    run.max_hp.times do |i|
      UI.sprite(out, hx + i * 30, y + 38, 24, 24, 'sprites/items/heart.png', a: i < run.hp ? 255 : 50)
    end
    gx = hx + 170
    UI.text(out, gx, y + 14, 'GOLD', 18, :dim)
    UI.text(out, gx, y + 30, run.gold.to_s, 36, :gold, font: UI::NUM_FONT)
    ix = gx + 90
    UI.text(out, ix, y + 14, 'BAG', 18, :dim)
    UI.sprite(out, ix, y + 38, 24, 24, 'sprites/items/scroll.png')
    UI.text(out, ix + 28, y + 34, "x#{run.items['hint']}", 26, :light, font: UI::NUM_FONT)
    UI.sprite(out, ix + 70, y + 38, 24, 24, 'sprites/items/potion.png')
    UI.text(out, ix + 98, y + 34, "x#{run.items['undo']}", 26, :light, font: UI::NUM_FONT)
    rx = ix + 150
    UI.text(out, rx, y + 14, 'RELICS', 18, :dim)
    run.relics.each_with_index do |id, i|
      UI.sprite(out, rx + i * 23, y + 39, 22, 22, "sprites/items/#{RELICS[id][:icon]}.png")
    end
    UI.text(out, rx, y + 40, 'none yet', 18, :locked) if run.relics.empty?
  end
end
