# Drawing helpers and the Ember palette. Layout code works in top-left
# coordinates like the design canvas (y grows down, 1280 x 720); these
# helpers flip to DragonRuby's bottom-left origin.

module UI
  W = 1280
  H = 720

  # Ember skin, from the Blunder Dungeon design.
  C = {
    bg: '#140809', panel: '#2a1012', edge: '#6e1f1c', inner: '#9a3324',
    paper: '#f3d9c4', paper_edge: '#c4775a', ink: '#0a0304', text: '#2a0f0c',
    muted: '#5a2a20', accent: '#a3221b', gold: '#ffc94a', light: '#f3d9c4',
    dim: '#d39a86', danger: '#ff4b3a', good: '#9bd65a', locked: '#7a4a40',
    sq_light: '#e8b48f', sq_dark: '#b0533b', hi_light: '#ffd166', hi_dark: '#e6a23c',
    hint_light: '#b9e88a', hint_dark: '#7fb84a', bad_light: '#ff8a7a', bad_dark: '#d9432f'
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
    out << { x: x, y: H - y - h, w: w, h: h, path: path }.merge(opts)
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

  # A line `thick` pixels wide, drawn as parallel one-pixel lines.
  def self.line(out, x1, y1, x2, y2, color, thick = 3)
    dx = (x2 - x1).abs
    dy = (y2 - y1).abs
    thick.times do |i|
      o = i - (thick - 1) / 2.0
      ox = dx > dy ? 0 : o
      oy = dx > dy ? o : 0
      out << { x: x1 + ox, y: H - y1 - oy, x2: x2 + ox, y2: H - y2 - oy, primitive_marker: :line }.merge(rgb(color))
    end
  end

  # A button like the design's: a key cap and a label. Returns its rect.
  def self.button(out, x, y, w, h, key, label, enabled = true, hot = false)
    fill = enabled ? (hot ? :gold : :paper) : :panel
    panel(out, x, y, w, h, fill, :ink, enabled ? :paper_edge : nil)
    size = h >= 64 ? 30 : 26
    if key
      kw = key.length > 1 ? 56 : 36
      out << rect(x + 12, y + (h - 36) / 2, kw, 36, enabled ? (hot ? :ink : :gold) : :locked)
      text(out, x + 12 + kw / 2, y + (h - 36) / 2 + 5, key, 24, enabled && hot ? :gold : :ink, anchor_x: 0.5)
      text(out, x + 26 + kw, y + (h - size) / 2 - 2, label, size, enabled ? :text : :dim)
    else
      text(out, x + w / 2, y + (h - size) / 2 - 2, label, size, enabled ? :text : :dim, anchor_x: 0.5)
    end
    [x, y, w, h]
  end

  def self.hover?(mouse, rect)
    inside?(mouse, *rect)
  end

  def self.clicked?(mouse, rect)
    mouse.click && inside?(mouse.click, *rect)
  end

  def self.clock(seconds)
    s = seconds.to_i
    m = (s / 60).to_i
    r = s - m * 60
    "#{m}:#{r < 10 ? '0' : ''}#{r}"
  end
end

