# Music: each screen asks for a slot (title, explore, puzzle, boss, shop,
# victory, defeat) and the player crossfades to it on two channels. Loops
# repeat; the victory and defeat jingles play once. Tracks are made by
# tools/gen_eleven.py; a slot without a track is silence.
module Music
  GAIN = 0.6
  FADE_TICKS = 50
  @want = nil
  @slot = :none
  @ch = :music_a
  @old = nil

  def self.want(slot)
    @want = slot
  end

  def self.update
    a = Sfx.audio
    return if a.nil?
    if Sfx.muted?
      a.delete(:music_a)
      a.delete(:music_b)
      @slot = :none
      return
    end
    slot = @want && ELEVEN_MUSIC[@want] ? @want : nil
    if slot != @slot
      a.delete(@old) if @old
      @old = @ch
      @ch = @ch == :music_a ? :music_b : :music_a
      if slot
        info = ELEVEN_MUSIC[slot]
        a[@ch] = { input: "sounds/eleven/music/#{slot}.ogg", looping: info[:loops], gain: info[:loops] ? 0.0 : GAIN }
      else
        a.delete(@ch)
      end
      @slot = slot
    end
    step = GAIN / FADE_TICKS
    cur = a[@ch]
    cur[:gain] = [cur[:gain] + step, GAIN].min if cur
    old = @old && a[@old]
    if old
      old[:gain] -= step
      if old[:gain] <= 0
        a.delete(@old)
        @old = nil
      end
    end
  end
end
