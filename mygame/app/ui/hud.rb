# Keep health, consumables and the three-solve streak visible in combat.
module Hud
  H = 72
  HEART_X = 407
  GOLD_X = 584
  BAG_X = 689
  RELIC_X = 932

  def self.top
    16 - UI.spread
  end

  def self.guide_rect
    [1044, top + 10, 54, 52]
  end

  def self.heart_center(i)
    [HEART_X + i * 32 + 15, top + H / 2]
  end

  def self.gold_center
    [GOLD_X + 54, top + H / 2]
  end

  def self.render(out, run, title)
    y = top
    UI.panel(out, 24, y, 1232, H, :panel, :ink, :edge)
    UI.text(out, 44, y + 10, "FLOOR #{run.floor_index + 1}", 23, :light)
    Run::FLOORS.times do |i|
      color = i < run.floor_index ? :good : (i == run.floor_index ? :gold : :locked)
      out << UI.rect(44 + i * 24, y + 42, 20, 7, color)
    end
    UI.fit(out, 134, y + 15, title, 39, :gold, 250)
    [395, 574, 678, 815].each { |x| out << UI.rect(x, y + 15, 2, 42, :edge) }
    run.max_hp.times do |i|
      UI.sprite(out, HEART_X + i * 32, y + 21, 30, 30, 'sprites/items/heart.png', a: i < run.hp ? 255 : 42)
    end
    UI.sprite(out, GOLD_X, y + 20, 32, 32, 'sprites/items/coin.png')
    UI.fit(out, GOLD_X + 35, y + 14, run.gold.to_s, 40, :gold, 52, font: UI::NUM_FONT)
    %w[hint undo].each_with_index do |key, i|
      x = BAG_X + i * 62
      path = key == 'hint' ? 'scroll' : 'potion'
      UI.sprite(out, x, y + 21, 30, 30, "sprites/items/#{path}.png")
      UI.fit(out, x + 31, y + 16, run.items[key].to_s, 35, :light, 29, font: UI::NUM_FONT)
    end
    streak = run.stats[:streak]
    UI.fit(out, 830, y + 10, "Streak #{streak}", 23, streak > 0 ? :teal : :dim, 94)
    Run::STREAK_REWARD.times do |i|
      filled = streak > 0 && (streak - 1) % Run::STREAK_REWARD >= i
      out << UI.rect(830 + 28 * i, y + 42, 24, 7, filled ? :teal : :locked)
    end
    run.relics.each_with_index do |id, i|
      x = RELIC_X + (i % 4) * 25
      row = run.relics.length <= 4 ? 24 : 11 + (i >> 2) * 25
      UI.sprite(out, x, y + row, 24, 24, "sprites/items/#{RELICS[id][:icon]}.png")
    end
    UI.button(out, *guide_rect, nil, '?', true, $gtk && UI.hover?($gtk.args.inputs.mouse, guide_rect))
  end
end
