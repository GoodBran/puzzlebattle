# Relics last for one run. Each one changes a rule the Run or the Room checks
# with run.relic?(id). The icon names a sprite in sprites/items/.
RELICS = {
  'lantern' => { name: 'Patient Lantern', rarity: 'COMMON', icon: 'lantern',
                 desc: 'Stuck 30 s? The piece glows.' },
  'iron_heart' => { name: 'Iron Heart', rarity: 'RARE', icon: 'heart',
                    desc: '+1 max heart. Heal 1.' },
  'gold_tooth' => { name: 'Gold Tooth', rarity: 'COMMON', icon: 'coin',
                    desc: 'Rooms pay +50% gold.' },
  'second_wind' => { name: 'Second Wind', rarity: 'RARE', icon: 'scroll',
                     desc: 'First mistake per room is free.' },
  'oracle_eye' => { name: "Oracle's Eye", rarity: 'COMMON', icon: 'eye',
                    desc: 'Hints show the whole move.' },
  'phoenix' => { name: 'Phoenix Feather', rarity: 'RARE', icon: 'feather',
                 desc: 'Die once, rise with 2 hearts.' },
  'echo_scroll' => { name: 'Scroll of Echoes', rarity: 'COMMON', icon: 'scroll',
                     desc: 'Echo rooms pay double.' },
  'mending' => { name: 'Mending Moss', rarity: 'COMMON', icon: 'flower',
                 desc: 'Shrines heal 2 hearts.' }
}
