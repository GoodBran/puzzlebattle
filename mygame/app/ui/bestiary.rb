# Each monster represents a tactical theme from the miner.
module Bestiary
  SPRITES = {
    'backRankSpecter' => 'ghost', 'forkSpider' => 'spider', 'loosePieceGoblin' => 'goblin',
    'pinSerpent' => 'serpent', 'panicImp' => 'imp', 'discoveryMimic' => 'mimic',
    'shadowOoze' => 'ooze', 'matingWraith' => 'wraith', 'hourglassGolem' => 'golem'
  }

  TIPS = {
    'backRankSpecter' => 'Look for a check along the back rank.',
    'forkSpider' => 'Can one piece attack two targets at once?',
    'loosePieceGoblin' => 'Count the attackers and defenders on each target.',
    'pinSerpent' => 'Which defender is tied to a more valuable piece?',
    'panicImp' => 'Imagine passing your turn. What would they play?',
    'discoveryMimic' => 'Look for an attack hidden behind another piece.',
    'shadowOoze' => 'Check forcing moves, then look for a quiet threat.',
    'matingWraith' => "Count the king's exits before you give check.",
    'hourglassGolem' => 'Slow down. Check their strongest reply first.'
  }

  def self.sprite(monster)
    "sprites/monsters/#{SPRITES[monster] || 'ghost'}.png"
  end

  def self.boss(boss)
    return sprite(boss[:monster]) if boss[:guardian]
    name = boss[:name].to_s
    return 'sprites/monsters/golem.png' if name.include?('Golem')
    return 'sprites/monsters/wyrm.png' if name.include?('Wyrm') || name.include?('Hydra')
    'sprites/monsters/lich.png'
  end
end
