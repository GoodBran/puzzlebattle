# Relics last for one run. Each one changes a rule the Run or the Room checks
# with run.relic?(id). The icon names a sprite in sprites/items/.
RELICS = {
  'lantern' => { name: 'Patient Lantern', rarity: 'COMMON', icon: 'lantern',
                 desc: 'After 30 seconds on a puzzle, the piece to move glows.' },
  'iron_heart' => { name: 'Iron Heart', rarity: 'RARE', icon: 'heart',
                    desc: '+1 max heart, and heal one now.' },
  'gold_tooth' => { name: 'Gold Tooth', rarity: 'COMMON', icon: 'coin',
                    desc: 'Rooms pay half again as much gold.' },
  'second_wind' => { name: 'Second Wind', rarity: 'RARE', icon: 'scroll',
                     desc: 'Your first wrong move in each room costs no heart.' },
  'oracle_eye' => { name: "Oracle's Eye", rarity: 'COMMON', icon: 'eye',
                    desc: 'A hint scroll shows the piece and its square at once.' },
  'phoenix' => { name: 'Phoenix Feather', rarity: 'RARE', icon: 'feather',
                 desc: 'The first time you would fall, rise again with 2 hearts.' },
  'echo_scroll' => { name: 'Scroll of Echoes', rarity: 'COMMON', icon: 'scroll',
                     desc: 'Echo rooms pay double gold.' },
  'mending' => { name: 'Mending Moss', rarity: 'COMMON', icon: 'flower',
                 desc: 'Shrines heal 2 hearts instead of 1.' }
}
