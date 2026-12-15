# Sound: one-shot effects on rotating channels, and the dungeon's ambience
# on a loop. M mutes everything. A sound made with ElevenLabs
# (sounds/eleven/sfx, tools/gen_eleven.py) is used where there is one; the
# rest are synthesized by tools/bake_sounds.rb.
module Sfx
  CHANNELS = %i[sfx0 sfx1 sfx2 sfx3 sfx4 sfx5 sfx6 sfx7]
  AMBIENCE_GAIN = 0.45
  @slot = 0
  @muted = false
  @last = {}

  def self.muted?
    @muted
  end

  def self.audio
    $gtk && $gtk.args && $gtk.args.audio
  end

  def self.path(name)
    ELEVEN_SFX.include?(name) ? "sounds/eleven/sfx/#{name}.wav" : "sounds/#{name}.wav"
  end

  # Plays a sound. The same sound twice within `gap` ticks plays once.
  def self.play(name, gain = 0.6, pitch = 1.0, gap = 2)
    a = audio
    return if @muted || a.nil?
    now = Kernel.tick_count
    return if @last[name] && now - @last[name] < gap
    @last[name] = now
    @slot = (@slot + 1) % CHANNELS.length
    a[CHANNELS[@slot]] = { input: path(name), gain: gain, pitch: pitch }
  end

  # Keeps the dungeon's air looping under the music.
  def self.ambience
    a = audio
    return if a.nil?
    if @muted || !ELEVEN_AMBIENCE
      a.delete(:ambience)
      return
    end
    a[:ambience] ||= { input: 'sounds/eleven/ambience.ogg', looping: true, gain: AMBIENCE_GAIN }
  end

  def self.toggle_mute
    @muted = !@muted
    a = audio
    if @muted && a
      CHANNELS.each { |c| a.delete(c) }
      a.delete(:ambience)
    end
  end
end
