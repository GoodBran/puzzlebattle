# Drawing helpers and the Ember palette. Layout code works in top-left
# coordinates like the design canvas (y grows down, 1280 x 720); these
# helpers flip to DragonRuby's bottom-left origin.

module UI
  W = 1280
  H = 720

  # DragonRuby keeps the logical origin and input coordinates in the central
  # 1280 x 720 area. A taller or wider display adds space on both sides.
  class << self
    attr_reader :screen, :spread, :scene_rect, :scene_scale
  end

  def self.resize(bounds)
    return if @screen == bounds
    @screen = bounds
    w, h = bounds[:w], bounds[:h]
    @spread = [[((h - H) * 0.25).round, 0].max, 26].min
    @scene_scale = [w.to_f / W, h.to_f / H].max
    sw = (W * @scene_scale).ceil
    sh = (H * @scene_scale).ceil
    x = bounds[:x] - ((sw - w) * 0.5).floor
    y = H - bounds[:y] - h - ((sh - h) * 0.5).floor
    @scene_rect = [x, y, sw, sh]
  end

  resize(x: 0, y: 0, w: W, h: H)

  def self.footer(rect)
    return rect if @spread.zero?
    [rect[0], rect[1] + @spread, rect[2], rect[3]]
  end

  def self.footer_button(out, mouse, bounds, key, label, enabled = true)
    rect = footer(bounds)
    button(out, *rect, key, label, enabled, hover?(mouse, rect))
  end

  # Ember skin, from the Blunder Dungeon design.
  C = {
    bg: '#180e19', panel: '#311b25', edge: '#733639', inner: '#ad5841',
    paper: '#f3d9c4', paper_edge: '#c4775a', ink: '#0a0304', text: '#2a0f0c',
    muted: '#5a2a20', accent: '#a3221b', gold: '#ffc94a', light: '#f3d9c4',
    dim: '#e1aa90', danger: '#ff6350', good: '#b2e76a', locked: '#855458',
    teal: '#52e5de', violet: '#bc9dfb', ember: '#ff9242', cream: '#fff1cd',
    hi_light: '#ffe678', hi_dark: '#dc9f3b',
    hint_light: '#c8ed91', hint_dark: '#85bf53', bad_light: '#ff9680', bad_dark: '#dc4852'
  }

  # Jersey 15 reads well at every size, digits and chess moves included.
  # Pixelify Sans is kept for the big display words (no digits in those).
  FONT = 'fonts/Jersey15.ttf'
  TITLE_FONT = 'fonts/PixelifySans.ttf'
  NUM_FONT = 'fonts/Jersey10.ttf'

  @rgb = {}

  def self.rgb(name)
    @rgb[name] ||= begin
      hex = C[name] || name.to_s
      hex = hex.delete('#')
      { r: hex[0, 2].to_i(16), g: hex[2, 2].to_i(16), b: hex[4, 2].to_i(16) }
    end
  end

  def self.rect(x, y, w, h, color, a = 255)
    { x: x, y: H - y - h, w: w, h: h, path: :pixel, a: a }.merge(rgb(color))
  end

  def self.frame(out, x, y, w, h, color, thick = 3, a = 255)
    out << rect(x, y, w, thick, color, a)
    out << rect(x, y + h - thick, w, thick, color, a)
    out << rect(x, y + thick, thick, h - thick * 2, color, a)
    out << rect(x + w - thick, y + thick, thick, h - thick * 2, color, a)
  end

  def self.segment(out, x1, y1, x2, y2, color, width, a = 255)
    dx = x2 - x1
    dy = y2 - y1
    len = Math.sqrt(dx * dx + dy * dy)
    return if len.zero?
    p = rect((x1 + x2 - len) * 0.5, (y1 + y2 - width) * 0.5, len, width, color, a)
    p[:angle] = Math.atan2(-dy, dx) * 180 / Math::PI
    out << p
  end

  def self.arrowhead(out, x, y, dx, dy, depth, radius, color, a)
    angle = Math.atan2(-dy, dx) * 180 / Math::PI
    sprite(out, x - depth * (1 + dx) * 0.5, y - radius - depth * dy * 0.5, depth, radius * 2,
           'sprites/fx/arrow.png', { angle: angle, a: a }.merge(rgb(color)))
  end

  # A panel: fill, a hard outline and an inner edge line, like the design's cards.
  def self.panel(out, x, y, w, h, fill, outline = :ink, inner = nil, shadow = true)
    out << rect(x + 6, y + 6, w, h, :ink) if shadow
    out << rect(x, y, w, h, outline)
    out << rect(x + 4, y + 4, w - 8, h - 8, inner) if inner
    pad = inner ? 7 : 4
    out << rect(x + pad, y + pad, w - pad * 2, h - pad * 2, fill)
  end

  def self.text(out, x, y, str, size, color, opts = {})
    out << {
      x: x, y: H - y, text: str.to_s, size_px: size, font: opts[:font] || FONT,
      anchor_x: opts[:anchor_x] || 0, anchor_y: 1, primitive_marker: :label
    }.merge(rgb(color))
  end

  def self.fit(out, x, y, str, size, color, max_w, opts = {})
    w = width(str, size, opts[:font] || FONT)
    size = (size * max_w / w.to_f).floor if w > max_w
    text(out, x, y, str, size, color, opts)
  end

  # A speech bubble: paper with an ink edge and a tail on the left pointing
  # at whoever speaks. Returns its height.
  def self.bubble(out, x, y, w, str, size, color = :text, tail = :left)
    lines = wrap(str, size, w - 40)
    h = lines.length * (size + 4) + 28
    if tail == :up
      out << rect(x + 30, y - 14, 18, 18, :ink)
      out << rect(x + 34, y - 8, 10, 12, :paper)
    else
      out << rect(x - 14, y + 18, 18, 18, :ink)
      out << rect(x - 8, y + 22, 12, 10, :paper)
    end
    out << rect(x, y, w, h, :ink)
    out << rect(x + 4, y + 4, w - 8, h - 8, :paper)
    if tail == :up
      out << rect(x + 34, y - 4, 10, 8, :paper)
    else
      out << rect(x - 4, y + 22, 8, 10, :paper)
    end
    ty = y + 14
    lines.each do |l|
      text(out, x + 20, ty, l, size, color)
      ty += size + 4
    end
    h
  end

  def self.sprite(out, x, y, w, h, path, opts = {})
    sprite = { x: x, y: H - y - h, w: w, h: h, path: path }
    # Keep the playing grid crisp. Filter rescaled icons and board previews.
    if path.start_with?('sprites/pieces/')
      sprite[:scale_quality_enum] = w == BoardView::SQ ? 0 : 1
    end
    out << sprite.merge(opts)
  end

  def self.glow(out, x, y, size, color, a)
    sprite(out, x - size / 2, y - size / 2, size, size, 'sprites/fx/glow.png',
           { a: a, blendmode_enum: 2, scale_quality_enum: 1 }.merge(rgb(color)))
  end

  def self.backdrop(out, intensity = 116)
    out << @screen.merge(path: :pixel).merge(rgb(:bg))
    sprite(out, *@scene_rect, 'sprites/scenes/hall.png', a: intensity)
  end

  # Width of a string, from DragonRuby's text measure (size_enum 0 is 22 px).
  def self.width(str, size, font = FONT)
    if $gtk
      w, = $gtk.calcstringbox(str.to_s, (size - 22) / 2.0, font)
      w
    else
      str.to_s.length * size * 0.45
    end
  end

  # Splits text into lines no wider than `max_w`.
  def self.wrap(str, size, max_w, font = FONT)
    lines = []
    line = ''
    str.to_s.split(' ').each do |word|
      trial = line.empty? ? word : line + ' ' + word
      if width(trial, size, font) > max_w && !line.empty?
        lines << line
        line = word
      else
        line = trial
      end
    end
    lines << line unless line.empty?
    lines
  end

  # Draws wrapped text; returns the y below the last line.
  def self.paragraph(out, x, y, str, size, color, max_w, line_h = nil, opts = {})
    line_h ||= (size * 1.35).round
    wrap(str, size, max_w, opts[:font] || FONT).each do |l|
      text(out, x, y, l, size, color, opts)
      y += line_h
    end
    y
  end

  def self.inside?(point, x, y, w, h)
    return false unless point
    px = point.x
    py = H - point.y
    px >= x && px < x + w && py >= y && py < y + h
  end

  # A button like the design's: a key cap and a label. Returns its rect.
  def self.button(out, x, y, w, h, key, label, enabled = true, hot = false)
    fill = enabled ? (hot ? :gold : :paper) : :panel
    panel(out, x, y, w, h, fill, :ink, enabled ? :paper_edge : nil)
    if enabled
      out << rect(x + 7, y + 7, w - 14, 3, :cream, 200)
      out << rect(x + 7, y + h - 11, w - 14, 4, hot ? :inner : :paper_edge, 115)
    end
    size = h >= 64 ? 30 : 26
    if key
      kw = key.length > 1 ? 56 : 36
      out << rect(x + 12, y + (h - 36) / 2, kw, 36, enabled ? (hot ? :ink : :gold) : :locked)
      text(out, x + 12 + kw / 2, y + (h - 36) / 2 + 5, key, 24, enabled && hot ? :gold : :ink, anchor_x: 0.5)
      fit(out, x + 26 + kw, y + (h - size) / 2 - 2, label, size, enabled ? :text : :dim, w - 38 - kw)
    else
      text(out, x + w / 2, y + (h - size) / 2 - 2, label, size, enabled ? :text : :dim, anchor_x: 0.5)
    end
    [x, y, w, h]
  end

  def self.hover?(mouse, rect)
    inside?(mouse, *rect)
  end

  def self.clicked?(mouse, rect)
    inside?(mouse.buttons.left.click, *rect)
  end

  def self.clock(seconds)
    s = seconds.to_i
    m = (s / 60).to_i
    r = s - m * 60
    "#{m}:#{r < 10 ? '0' : ''}#{r}"
  end
end

