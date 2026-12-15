# Written by tools/gen_eleven.py: the ElevenLabs audio that exists.

ELEVEN_SFX = %w[banish boss_die boss_hit buy capture coin correct death deny descend heal hint phoenix pick place potion relic shield step wrong]
ELEVEN_MUSIC = {
  'title' => { loops: true, seconds: 55.5 },
  'explore' => { loops: true, seconds: 56.2 },
  'puzzle' => { loops: true, seconds: 57.0 },
  'boss' => { loops: true, seconds: 57.0 },
  'shop' => { loops: true, seconds: 56.2 },
  'victory' => { loops: false, seconds: 10.4 },
  'defeat' => { loops: false, seconds: 10.2 },
}
ELEVEN_AMBIENCE = true
