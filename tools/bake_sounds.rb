# Synthesizes the game's sound effects and the dungeon ambience into
# mygame/sounds/ as 16-bit mono WAVs. Each sound is a function of time in
# seconds returning a sample in -1..1, so it can be tuned by ear and rebaked.
# Run: ruby tools/bake_sounds.rb
require 'fileutils'

RATE = 44_100
OUT = File.expand_path('../mygame/sounds', __dir__)
TAU = Math::PI * 2

def write_wav(name, seconds)
  n = (seconds * RATE).to_i
  data = Array.new(n) do |i|
    v = yield(i / RATE.to_f, i)
    v = 1.0 if v > 1.0
    v = -1.0 if v < -1.0
    # Fade the last 5 ms so nothing clicks off.
    tail = n - i
    v *= tail / 220.0 if tail < 220
    (v * 32_000).round
  end
  bytes = data.pack('s<*')
  header = ['RIFF', 36 + bytes.bytesize, 'WAVE', 'fmt ', 16, 1, 1, RATE, RATE * 2, 2, 16, 'data', bytes.bytesize]
           .pack('a4Va4a4VvvVVvva4V')
  FileUtils.mkdir_p(OUT)
  File.binwrite(File.join(OUT, "#{name}.wav"), header + bytes)
end

# Deterministic white noise, -1..1.
def noise(n)
  x = (n * 1_103_515_245 + 12_345 + (n >> 5) * 40_503) & 0x7fff
  x / 16_384.0 - 1.0
end

def sine(f, t)
  Math.sin(TAU * f * t)
end

# A softened square wave, for the chiptune notes.
def buzz(f, t, hard = 3.0)
  Math.tanh(hard * Math.sin(TAU * f * t))
end

def bell(f, t, decay)
  return 0.0 if t < 0
  [[1.0, 1.0], [2.76, 0.4], [5.4, 0.15]].each_with_index.inject(0.0) do |sum, ((r, a), i)|
    sum + a * Math.sin(TAU * f * r * t) * Math.exp(-t * decay * (1 + 0.5 * i))
  end
end

def attack(t, secs = 0.002)
  t < secs ? t / secs : 1.0
end

# One-pole low-pass filter over a stream of samples.
class LowPass
  def initialize(a)
    @a = a
    @y = 0.0
  end

  def <<(x)
    @y += @a * (x - @y)
  end
end

# Notes played one after another: [[freq, start, length], ...].
def notes(t, list, voice)
  list.inject(0.0) do |sum, (f, at, len)|
    local = t - at
    next sum if local < 0 || local > len + 0.4
    sum + voice.call(f, local, len)
  end
end

# ---- the board ----

write_wav('pick', 0.07) do |t, n|
  (sine(1700, t) * Math.exp(-t * 90) * 0.22 + noise(n) * Math.exp(-t * 320) * 0.18) * attack(t)
end

# A wooden piece set down: a hollow knock with a click on top.
write_wav('place', 0.16) do |t, n|
  f = 150 + 120 * Math.exp(-t * 60)
  body = Math.sin(TAU * f * t) * Math.exp(-t * 38) * 0.55
  click = noise(n) * Math.exp(-t * 420) * 0.45
  ring = sine(880, t) * Math.exp(-t * 90) * 0.15
  (body + click + ring) * attack(t)
end

lp = LowPass.new(0.25)
write_wav('capture', 0.32) do |t, n|
  f = 120 + 140 * Math.exp(-t * 50)
  body = Math.sin(TAU * f * t) * Math.exp(-t * 22) * 0.6
  crunch = (lp << noise(n)) * Math.exp(-t * 18) * 0.9
  click = noise(n * 3) * Math.exp(-t * 300) * 0.4
  (body + crunch + click) * attack(t)
end

# ---- answers ----

write_wav('correct', 0.5) do |t, _|
  (bell(784, t, 9) * 0.32 + bell(1175, t - 0.08, 7) * 0.36) * attack(t)
end

lp2 = LowPass.new(0.08)
write_wav('wrong', 0.5) do |t, n|
  growl = (buzz(98, t) + buzz(104, t)) * Math.exp(-t * 5) * 0.22
  thud = Math.sin(TAU * (50 + 80 * Math.exp(-t * 20)) * t) * Math.exp(-t * 10) * 0.5
  crack = (lp2 << noise(n)) * Math.exp(-t * 14) * 0.9
  (growl + thud + crack) * attack(t)
end

write_wav('potion', 0.55) do |t, _|
  bubbles = [0.0, 0.07, 0.13, 0.22, 0.3].each_with_index.inject(0.0) do |s, (at, i)|
    l = t - at
    next s if l < 0 || l > 0.08
    s + Math.sin(TAU * (500 + i * 140 + 2600 * l) * l) * Math.exp(-l * 40) * 0.3
  end
  clink = bell(2637, t - 0.36, 14) * 0.25
  bubbles + clink
end

write_wav('shield', 0.4) do |t, n|
  sweep = Math.sin(TAU * (400 + 1800 * t) * t)
  env = Math.sin(Math::PI * [t / 0.4, 1.0].min)**1.5
  (noise(n) * 0.25 + sweep * 0.25) * env
end

write_wav('phoenix', 0.9) do |t, n|
  f = 180 + 1400 * t**1.4
  rise = Math.sin(TAU * f * t) * 0.3 * Math.sin(Math::PI * [t / 0.9, 1.0].min)
  crackle = ((n * 2_654_435_761 >> 9) % 47 < 2 ? noise(n) : 0.0) * 0.6 * Math.exp(-t * 2)
  rise + crackle + bell(1568, t - 0.55, 5) * 0.25
end

# The ghost lets go: a falling wail, and a sparkle running up over it.
write_wav('banish', 1.3) do |t, _|
  f = 220 + 700 * Math.exp(-t * 2.2) + 12 * Math.sin(TAU * 6 * t)
  wail = Math.sin(TAU * f * t + 2 * Math.sin(TAU * 3 * t)) * Math.exp(-t * 2.4) * 0.28 * attack(t, 0.04)
  sparkle = notes(t, [[1047, 0.12, 0.1], [1319, 0.2, 0.1], [1568, 0.28, 0.1], [2093, 0.36, 0.5]],
                  ->(fr, l, _) { bell(fr, l, 8) * 0.22 })
  wail + sparkle
end

lp3 = LowPass.new(0.05)
write_wav('boss_hit', 0.9) do |t, n|
  thud = Math.sin(TAU * (38 + 110 * Math.exp(-t * 14)) * t) * Math.exp(-t * 5) * 0.7
  burst = (lp3 << noise(n)) * Math.exp(-t * 6) * 1.6
  metal = (sine(311, t) + 0.6 * sine(467, t) + 0.4 * sine(733, t)) * Math.exp(-t * 7) * 0.15
  (thud + burst + metal) * attack(t)
end

lp4 = LowPass.new(0.02)
write_wav('boss_die', 2.4) do |t, n|
  rumble = (lp4 << noise(n)) * Math.exp(-t * 1.3) * 3.0
  growl = buzz(70 * Math.exp(-t * 0.5), t, 2) * Math.exp(-t * 1.8) * 0.25
  chord = (bell(523, t - 0.9, 2.5) + bell(659, t - 0.95, 2.5) + bell(784, t - 1.0, 2.2)) * 0.18
  (rumble + growl + chord) * attack(t, 0.01)
end

# ---- the run ----

write_wav('hint', 0.7) do |t, _|
  env = Math.sin(Math::PI * [t / 0.7, 1.0].min)
  shimmer = [2093, 2637, 3136, 3951].each_with_index.inject(0.0) do |s, (f, i)|
    s + sine(f, t) * (0.5 + 0.5 * Math.sin(TAU * (7 + i * 2) * t + i))
  end
  shimmer * env * 0.09
end

write_wav('coin', 0.28) do |t, _|
  (sine(2637, t) * Math.exp(-t * 30) * 0.25 + sine(3520, t - 0.05) * Math.exp(-[t - 0.05, 0].max * 20) * (t > 0.05 ? 0.25 : 0)) * attack(t)
end

write_wav('buy', 0.55) do |t, n|
  strike = noise(n) * Math.exp(-t * 160) * 0.35
  ding = bell(2093, t - 0.045, 9) * 0.45
  clink = sine(3136, t) * Math.exp(-t * 45) * 0.3
  (strike + ding + clink) * attack(t)
end

write_wav('relic', 0.9) do |t, _|
  list = [[784, 0.0, 0.06], [988, 0.06, 0.06], [1175, 0.12, 0.06], [1568, 0.18, 0.06], [1976, 0.24, 0.6]]
  notes(t, list, ->(f, l, len) { (sine(f, l) + 0.3 * sine(2 * f, l)) * Math.exp(-l * (len > 0.1 ? 4 : 14)) * 0.3 * attack(l) })
end

write_wav('heal', 0.8) do |t, _|
  list = [[523, 0.0, 0.5], [659, 0.1, 0.5], [784, 0.2, 0.5]]
  notes(t, list, ->(f, l, _) { sine(f, l) * Math.exp(-l * 4) * 0.22 * [l / 0.05, 1.0].min })
end

lp5 = LowPass.new(0.06)
write_wav('step', 0.85) do |t, n|
  foot = [0.0, 0.2].inject(0.0) { |s, at| l = t - at; l < 0 ? s : s + noise(n) * Math.exp(-l * 45) }
  foot = (lp5 << foot) * 2.2
  l = t - 0.32
  creak = l > 0 && l < 0.45 ? Math.tanh(4 * Math.sin(TAU * (170 + 60 * Math.sin(TAU * 5 * l)) * l)) * Math.sin(Math::PI * l / 0.45) * 0.12 : 0.0
  foot + creak
end

write_wav('tick', 0.035) do |t, _|
  sine(2400, t) * Math.exp(-t * 120) * 0.12
end

write_wav('deny', 0.26) do |t, _|
  on = t < 0.08 || (t > 0.12 && t < 0.2)
  on ? buzz(175, t) * 0.16 : 0.0
end

write_wav('death', 1.6) do |t, _|
  list = [[392, 0.0, 0.25], [311, 0.28, 0.25], [262, 0.56, 0.25], [196, 0.84, 0.7]]
  tones = notes(t, list, ->(f, l, len) { buzz(f, l, 2) * Math.exp(-l * (len > 0.3 ? 2 : 5)) * 0.18 * attack(l, 0.01) })
  tones + sine(55, t) * Math.exp(-t * 1.5) * 0.25
end

write_wav('victory', 1.8) do |t, _|
  list = [[523, 0.0, 0.12], [659, 0.13, 0.12], [784, 0.26, 0.12], [1047, 0.39, 0.9]]
  lead = notes(t, list, ->(f, l, len) { buzz(f, l, 1.5) * Math.exp(-l * (len > 0.5 ? 1.8 : 8)) * 0.16 * attack(l, 0.005) })
  pad = t > 0.39 ? (sine(262, t) + sine(330, t) + sine(392, t)) * Math.exp(-(t - 0.39) * 1.5) * 0.08 : 0.0
  lead + pad
end

lp6 = LowPass.new(0.04)
write_wav('descend', 1.1) do |t, n|
  sweep = (lp6 << noise(n)) * Math.sin(Math::PI * [t / 0.6, 1.0].min) * 1.6 * (t < 0.6 ? 1 : 0)
  boom = t > 0.45 ? Math.sin(TAU * (40 + 60 * Math.exp(-(t - 0.45) * 10)) * (t - 0.45)) * Math.exp(-(t - 0.45) * 4) * 0.7 : 0.0
  sweep + boom
end

puts "baked #{Dir[File.join(OUT, '*.wav')].length} sounds into #{OUT}"
