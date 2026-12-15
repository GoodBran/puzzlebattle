# The run's status strip across the top: which floor, where you are, and
# icons for hearts, gold, hint scrolls, undo potions and relics. No labels:
# the icons say what they are.
module Hud
  Y = 16
  H = 72
  HEART_X = 640
  GOLD_X = 800
  BAG_X = 930
  RELIC_X = 1090

  def self.heart_center(i)
    [HEART_X + i * 34 + 14, Y + H / 2]
  end

  def self.gold_center
    [GOLD_X + 60, Y + H / 2]
  end

  def self.render(out, run, title)
    UI.panel(out, 24, Y, 1232, H, :panel, :ink, :edge)
    # floor pips: done, here, ahead
    Run::FLOORS.times do |i|
      color = i < run.floor_index ? :good : (i == run.floor_index ? :gold : :locked)
      out << UI.rect(44, Y + 16 + i * 14, 10, 10, color)
    end
    UI.text(out, 70, Y + 14, title, 40, :gold)
    run.max_hp.times do |i|
      UI.sprite(out, HEART_X + i * 34, Y + 22, 28, 28, 'sprites/items/heart.png', a: i < run.hp ? 255 : 45)
    end
    UI.sprite(out, GOLD_X, Y + 22, 28, 28, 'sprites/items/coin.png')
    UI.text(out, GOLD_X + 36, Y + 14, run.gold.to_s, 44, :gold, font: UI::NUM_FONT)
    UI.sprite(out, BAG_X, Y + 22, 28, 28, 'sprites/items/scroll.png')
    UI.text(out, BAG_X + 32, Y + 16, run.items['hint'].to_s, 36, :light, font: UI::NUM_FONT)
    UI.sprite(out, BAG_X + 70, Y + 22, 28, 28, 'sprites/items/potion.png')
    UI.text(out, BAG_X + 102, Y + 16, run.items['undo'].to_s, 36, :light, font: UI::NUM_FONT)
    run.relics.each_with_index do |id, i|
      out << UI.rect(RELIC_X + i * 32, Y + 20, 30, 30, :ink)
      UI.sprite(out, RELIC_X + i * 32 + 3, Y + 23, 24, 24, "sprites/items/#{RELICS[id][:icon]}.png")
    end
  end
end
