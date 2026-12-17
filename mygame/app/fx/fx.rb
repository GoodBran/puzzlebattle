# Special effects, drawn over every screen: screen shake, flashes, a
# vignette, particles (sparks, dust, embers, coins), floating numbers and a
# fade between screens. Screens draw into Fx.out instead of the outputs;
# Fx.flush shakes their primitives and lays the effects on top. Positions
# here use the same top-left coordinates as UI.
module Fx
  @buf = []
  @parts = []
  @texts = []
  @shake_mag = 0.0
  @shake_left = 0
  @flash = nil
  @hurt = 0
  @fade = 0
  @fade_max = 1
  @ember_rate = 0.0
  @gentle = false

  def self.gentle?
    @gentle
  end

  def self.toggle_gentle
    @gentle = !@gentle
    reset
  end

  def self.out
    @buf
  end

  def self.begin_frame
    @buf = []
  end

  def self.reset
    @parts = []
    @texts = []
    @shake_left = 0
    @flash = nil
    @hurt = 0
  end

  # ---- effects to start ----

  def self.shake(mag, ticks)
    return if @gentle
    @shake_mag = [@shake_mag, mag].max if @shake_left > 0
    @shake_mag = mag if @shake_left <= 0
    @shake_left = [@shake_left, ticks].max
  end

  def self.flash(color, alpha, ticks)
    return if @gentle
    @flash = { color: color, alpha: alpha, left: ticks, max: ticks }
  end

  # The red edges of a hit.
  def self.hurt(ticks = 40)
    return if @gentle
    @hurt = ticks
  end

  def self.fade_in(ticks = 14)
    @fade = ticks
    @fade_max = ticks
  end

  # Rising embers along the bottom of the screen, `rate` per tick.
  def self.embers(rate)
    @ember_rate = @gentle ? 0 : rate
  end

  # A burst of square particles from (x, y).
  # opts: speed, life, size, gravity, drag, glow, spread (radians), angle, up
  def self.burst(x, y, color, count, opts = {})
    return if @gentle
    speed = opts[:speed] || 4.0
    life = opts[:life] || 40
    count.times do
      a = (opts[:angle] || 0) + (rand - 0.5) * (opts[:spread] || Math::PI * 2)
      v = speed * (0.35 + rand * 0.65)
      add_particle(x, y, Math.cos(a) * v, Math.sin(a) * v - (opts[:up] || 0), color,
                   (life * (0.6 + rand * 0.4)).to_i, opts[:size] || 6, opts[:gravity] || 0.15,
                   opts[:drag] || 0.96, opts[:glow])
    end
  end

  # Soft motes drifting upward, for wisps, healing and hints.
  def self.rise(x, y, color, count, w = 40, opts = {})
    return if @gentle
    count.times do
      add_particle(x + (rand - 0.5) * w, y + (rand - 0.5) * 10, (rand - 0.5) * 0.6, -(0.8 + rand * 1.6),
                   color, 40 + rand(40), opts[:size] || 5, -0.01, 0.99, opts.key?(:glow) ? opts[:glow] : true)
    end
  end

  # Coins that leap up from (x, y) and fly into (tx, ty).
  def self.coins(x, y, tx, ty, count)
    return if @gentle
    count.times do |i|
      p = add_particle(x + (rand - 0.5) * 30, y + (rand - 0.5) * 20, (rand - 0.5) * 6, -3 - rand * 3,
                       :gold, 70, 8, 0.0, 1.0, true)
      p[:home] = [tx, ty]
      p[:delay] = 10 + i * 2
    end
  end

  def self.text(str, x, y, color, size = 32)
    @texts << { str: str, x: x, y: y, color: color, size: size, life: 60, max: 60 }
  end

  def self.add_particle(x, y, vx, vy, color, life, size, gravity, drag, glow)
    p = { x: x, y: y, vx: vx, vy: vy, color: UI.rgb(color), life: life, max: life, size: size,
          gravity: gravity, drag: drag, glow: glow }
    @parts << p
    p
  end

  # ---- every frame ----

  def self.update
    if @ember_rate > 0 && rand < @ember_rate
      add_particle(UI.screen[:x] + rand * UI.screen[:w], UI::H - UI.screen[:y] + 4, (rand - 0.5) * 0.4, -(0.6 + rand * 1.0),
                   rand < 0.7 ? :danger : :gold, 160 + rand(120), rand < 0.8 ? 3 : 5, -0.002, 0.998, true)
    end
    @parts.each do |p|
      if p[:home] && (p[:delay] -= 1) <= 0
        dx = p[:home][0] - p[:x]
        dy = p[:home][1] - p[:y]
        p[:vx] = p[:vx] * 0.8 + dx * 0.06
        p[:vy] = p[:vy] * 0.8 + dy * 0.06
        p[:life] = 0 if dx.abs + dy.abs < 14
      else
        p[:vy] += p[:gravity]
      end
      p[:vx] *= p[:drag]
      p[:vy] *= p[:drag]
      p[:x] += p[:vx]
      p[:y] += p[:vy]
      p[:life] -= 1
    end
    @parts.reject! { |p| p[:life] <= 0 }
    @parts = @parts[(@parts.length - 600)..-1] if @parts.length > 600
    @texts.each do |t|
      t[:y] -= 0.9
      t[:life] -= 1
    end
    @texts.reject! { |t| t[:life] <= 0 }
    @shake_left -= 1 if @shake_left > 0
    @shake_mag *= 0.9 if @shake_left <= 0
    @hurt -= 1 if @hurt > 0
    @fade -= 1 if @fade > 0
    @flash[:left] -= 1 if @flash
    @flash = nil if @flash && @flash[:left] <= 0
  end

  def self.flush(outputs)
    dx = 0
    dy = 0
    if @shake_left > 0
      dx = ((rand - 0.5) * 2 * @shake_mag).round
      dy = ((rand - 0.5) * 2 * @shake_mag).round
    end
    @buf.each do |p|
      if dx != 0 || dy != 0
        p[:x] += dx
        p[:y] += dy
        if p[:x2]
          p[:x2] += dx
          p[:y2] += dy
        end
      end
      outputs << p
    end
    @parts.each do |p|
      a = p[:life] < 20 ? 255 * p[:life] / 20 : 255
      s = p[:size]
      outputs << { x: p[:x] - s / 2 + dx, y: UI::H - p[:y] - s / 2 - dy, w: s, h: s, path: :pixel, a: a,
                   r: p[:color][:r], g: p[:color][:g], b: p[:color][:b], blendmode_enum: p[:glow] ? 2 : 1 }
    end
    @texts.each do |t|
      a = t[:life] < 25 ? 255 * t[:life] / 25 : 255
      c = UI.rgb(t[:color])
      outputs << { x: t[:x] + 3 + dx, y: UI::H - t[:y] - 3 - dy, text: t[:str], size_px: t[:size], font: UI::NUM_FONT,
                   anchor_x: 0.5, anchor_y: 1, r: 10, g: 3, b: 4, a: a, primitive_marker: :label }
      outputs << { x: t[:x] + dx, y: UI::H - t[:y] - dy, text: t[:str], size_px: t[:size], font: UI::NUM_FONT,
                   anchor_x: 0.5, anchor_y: 1, r: c[:r], g: c[:g], b: c[:b], a: a, primitive_marker: :label }
    end
    outputs << UI.screen.merge(path: 'sprites/fx/vignette.png', r: 0, g: 0, b: 0, a: 65, scale_quality_enum: 1)
    if @hurt > 0
      outputs << UI.screen.merge(path: 'sprites/fx/vignette.png', r: 255, g: 40, b: 30,
                                 a: [(230 * @hurt / 40.0).to_i, 230].min, scale_quality_enum: 1)
    end
    if @flash
      c = UI.rgb(@flash[:color])
      outputs << UI.screen.merge(c).merge(path: :pixel, a: (@flash[:alpha] * @flash[:left] / @flash[:max].to_f).to_i)
    end
    if @fade > 0
      outputs << UI.screen.merge(path: :pixel, r: 10, g: 3, b: 4, a: (255 * @fade / @fade_max.to_f).to_i)
    end
  end
end
