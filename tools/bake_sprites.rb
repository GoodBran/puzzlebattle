# Bakes the pixel-art chess pieces and monsters into PNGs under mygame/sprites/.
# The art lives here as text maps, so it can be read and edited in a diff.
# Run: ruby tools/bake_sprites.rb
#
# Map letters: o = outline, f = fill, h = highlight, e = eyes or accent,
# s = shade, . = transparent.
require 'zlib'
require 'fileutils'

ROOT = File.expand_path('../mygame/sprites', __dir__)

def png(path, w, h, pixels)
  raw = ''.b
  h.times do |y|
    raw << "\x00".b
    w.times { |x| raw << pixels[y * w + x].pack('C4') }
  end
  chunk = lambda do |type, data|
    [data.bytesize].pack('N') + type + data + [Zlib.crc32(type + data)].pack('N')
  end
  out = "\x89PNG\r\n\x1a\n".b
  out << chunk.call('IHDR', [w, h, 8, 6, 0, 0, 0].pack('NNCCCCC'))
  out << chunk.call('IDAT', Zlib::Deflate.deflate(raw))
  out << chunk.call('IEND', '')
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, out)
end

def hex(c)
  c = c.delete('#')
  a = c.length == 8 ? c[6, 2].to_i(16) : 255
  [c[0, 2].to_i(16), c[2, 2].to_i(16), c[4, 2].to_i(16), a]
end

def bake(path, rows, colors)
  w = rows.first.length
  h = rows.length
  pixels = []
  rows.each do |row|
    row.each_char { |ch| pixels << (colors[ch] ? hex(colors[ch]) : [0, 0, 0, 0]) }
  end
  png(path, w, h, pixels)
end

# Pieces are 24 x 24 pixel art (option B on the design canvas, drawn at 2x
# in the game). Each piece is a few vector shapes in a 100 x 100 box, y down;
# the code turns them into pixels and adds the outline and the light, so the
# shapes stay easy to change. Detail shapes (bands, the bishop's slit, the
# knight's eye and mane) become inside lines.
PIECE_SIZE = 24
VEC = {
  'p' => { body: [[:circle, 50, 27, 12], [:rect, 36, 40, 64, 46], [:poly, [[42, 46], [58, 46], [66, 74], [34, 74]]], [:rect, 26, 74, 74, 86]],
           detail: [] },
  'r' => { body: [[:poly, [[28, 14], [38, 14], [38, 23], [45, 23], [45, 14], [55, 14], [55, 23], [62, 23], [62, 14], [72, 14], [72, 32], [28, 32]]],
                  [:poly, [[34, 32], [66, 32], [64, 70], [36, 70]]], [:rect, 30, 66, 70, 74], [:rect, 26, 74, 74, 86]],
           detail: [[:rect, 30, 31, 70, 35], [:rect, 30, 66, 70, 69]] },
  'n' => { body: [[:poly, [[46, 8], [55, 17], [67, 21], [77, 35], [81, 56], [77, 74], [32, 74], [35, 62], [47, 50], [40, 47], [27, 54], [19, 50], [15, 42], [22, 31], [37, 19]]],
                  [:rect, 26, 74, 74, 86]],
           detail: [[:circle, 41, 31, 4], [:line, 57, 20, 73, 52, 3]] },
  'b' => { body: [[:circle, 50, 11, 6], [:ellipse, 50, 36, 15, 19], [:rect, 35, 54, 65, 60], [:poly, [[43, 60], [57, 60], [64, 74], [36, 74]]], [:rect, 26, 74, 74, 86]],
           detail: [[:line, 57, 24, 47, 40, 4]] },
  'q' => { body: [[:poly, [[20, 18], [31, 40], [35, 14], [44, 38], [50, 10], [56, 38], [65, 14], [69, 40], [80, 18], [70, 56], [30, 56]]],
                  [:circle, 20, 17, 5], [:circle, 35, 13, 5], [:circle, 50, 9, 5], [:circle, 65, 13, 5], [:circle, 80, 17, 5],
                  [:poly, [[34, 56], [66, 56], [69, 74], [31, 74]]], [:rect, 24, 74, 76, 86]],
           detail: [[:rect, 30, 54, 70, 58], [:rect, 26, 73, 74, 76]] },
  'k' => { body: [[:rect, 46, 2, 54, 26], [:rect, 37, 9, 63, 17], [:ellipse, 50, 40, 23, 15], [:rect, 31, 40, 69, 56],
                  [:poly, [[36, 56], [64, 56], [69, 74], [31, 74]]], [:rect, 24, 74, 76, 86]],
           detail: [[:rect, 31, 53, 69, 57], [:rect, 26, 73, 74, 76]] }
}

def inside_poly?(x, y, pts)
  inside = false
  j = pts.length - 1
  pts.each_with_index do |(xi, yi), i|
    xj, yj = pts[j]
    inside = !inside if (yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi).to_f + xi
    j = i
  end
  inside
end

def in_shape?(s, x, y)
  case s[0]
  when :circle then (x - s[1])**2 + (y - s[2])**2 <= s[3]**2
  when :ellipse then ((x - s[1]) / s[3].to_f)**2 + ((y - s[2]) / s[4].to_f)**2 <= 1
  when :rect then x >= s[1] && x <= s[3] && y >= s[2] && y <= s[4]
  when :poly then inside_poly?(x, y, s[1])
  when :line
    x0, y0, x1, y1, w = s[1..]
    dx = x1 - x0
    dy = y1 - y0
    t = (((x - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy).to_f).clamp(0, 1)
    (x - x0 - t * dx)**2 + (y - y0 - t * dy)**2 <= (w / 2.0)**2
  end
end

# The piece as rows of map letters: o outline, l inside line, h light edge,
# f fill, s shade edge, . clear. A pixel is solid when half its area is inside.
def piece_rows(role, n = PIECE_SIZE)
  v = VEC[role]
  scale = 88.0 / (n - 2)
  x0 = 50 - (n - 2) / 2.0 * scale
  grid = Array.new(n) { '.' * n }
  n.times do |j|
    n.times do |i|
      hits = 0
      4.times do |sy|
        4.times do |sx|
          x = x0 + (i - 1 + (sx + 0.5) / 4) * scale
          y = (j - 1 + (sy + 0.5) / 4) * scale + 1
          hits += 1 if v[:body].any? { |s| in_shape?(s, x, y) }
        end
      end
      next unless hits >= 8
      cx = x0 + (i - 0.5) * scale
      cy = (j - 0.5) * scale + 1
      grid[j][i] = v[:detail].any? { |s| in_shape?(s, cx, cy) } ? 'o' : '#'
    end
  end
  solid = ->(r, c) { r >= 0 && r < n && c >= 0 && c < n && grid[r][c] != '.' }
  out = grid.map(&:dup)
  n.times do |r|
    n.times do |c|
      ch = grid[r][c]
      if ch == 'o' then out[r][c] = 'l'
      elsif ch == '.'
        out[r][c] = [-1, 0, 1].product([-1, 0, 1]).any? { |dr, dc| solid.(r + dr, c + dc) } ? 'o' : '.'
      else
        # Light comes from the upper left.
        out[r][c] = if !solid.(r, c - 1) || !solid.(r - 1, c) then 'h'
                    elsif !solid.(r, c + 1) || !solid.(r + 1, c) then 's'
                    else 'f'
                    end
      end
    end
  end
  out
end

# Ember: bone-white and soot-black pieces, both outlined in near-black; the
# black pieces draw their inside lines lighter so they show.
WHITE = { 'o' => '#0a0304', 'l' => '#0a0304', 'f' => '#f6e2cc', 'h' => '#ffffff', 's' => '#c99a7e' }
BLACK = { 'o' => '#0a0304', 'l' => '#b0705e', 'f' => '#2e100d', 'h' => '#9a5446', 's' => '#170605' }

PIECE_ROLES = %w[p n b r q k]
PIECE_ROLES.each do |role|
  rows = piece_rows(role)
  bake("#{ROOT}/pieces/w#{role}.png", rows, WHITE)
  bake("#{ROOT}/pieces/b#{role}.png", rows, BLACK)
end

# A preview of every piece on Ember squares at the game's 2x, for checking
# the art without the game: ruby tools/bake_sprites.rb preview.png
if ARGV[0]
  sq = 60
  zoom = 2
  pad = (sq - PIECE_SIZE * zoom) / 2
  w = sq * 6
  h = sq * 2
  light = hex('#e8b48f')
  dark = hex('#b0533b')
  px = Array.new(w * h) { [0, 0, 0, 255] }
  2.times do |row|
    6.times do |col|
      bg = (row + col).even? ? light : dark
      sq.times { |y| sq.times { |x| px[(row * sq + y) * w + col * sq + x] = bg } }
      colors = row.zero? ? WHITE : BLACK
      rows = piece_rows(PIECE_ROLES[col])
      PIECE_SIZE.times do |y|
        PIECE_SIZE.times do |x|
          c = colors[rows[y][x]]
          next unless c
          zoom.times { |dy| zoom.times { |dx| px[(row * sq + pad + y * zoom + dy) * w + col * sq + pad + x * zoom + dx] = hex(c) } }
        end
      end
    end
  end
  png(ARGV[0], w, h, px)
end

MONSTERS = {
  'ghost' => [%w[................ .....oooooo..... ....offffffo.... ...offffffffo... ..offffffffffo.. ..offeefffeefo.. ..offeefffeefo.. ..offffffffffo.. ..offfoooofffo.. ..offffffffffo.. ..offffffffsso.. ..offffffffsso.. ..offffffsssso.. ..offo.offo.oo.. ..oo....oo...... ................],
              { 'o' => '#0a0304', 'f' => '#cfe7e3', 's' => '#8fb3ae', 'e' => '#ff4b3a' }],
  'spider' => [%w[................ ..o..........o.. ...o..oooo..o... ....ooffffoo.... ..ooofeffefooo.. .o..offffffo..o. ...offffffffo... ..o.offffffo.o.. .o...offffo...o. ....o.oooo.o.... ...o........o... ..o..........o.. ................ ................ ................ ................],
               { 'o' => '#0a0304', 'f' => '#b99ad6', 'e' => '#ff4b3a' }],
  'goblin' => [%w[................ ................ ..oo........oo.. ..ofoooooooofo.. ...offffffffo... ...ofeffffefo... ...offffffffo... ...offoooooffo.. ....offffffo.... ...offffffffo... ..offffffffffo.. ..offo....offo.. ..oo......oo.... ................ ................ ................],
               { 'o' => '#0a0304', 'f' => '#9bd65a', 'e' => '#ff4b3a' }],
  'serpent' => [%w[................ .........oooo... ........offffo.. ........ofeffo.. .........offo... ....oooo..ffo... ...offffo.offo.. ..offoofffffo... ..ofo..offfo.... ..offo.......... ...offoooooo.... ....offffffffo.. .....oooooooo... ................ ................ ................],
                { 'o' => '#0a0304', 'f' => '#e6a23c', 'e' => '#ff4b3a' }],
  'imp' => [%w[................ ...o........o... ...oo......oo... ...ofoooooofo... ....offffffo.... ...ofeffffefo... ...offffffffo... ...offoffoffo... ....offffffo.... .....oooooo..... ....offffffo.... ...ofo.ff.ofo... ...oo..oo..oo... ................ ................ ................],
            { 'o' => '#0a0304', 'f' => '#ff6b5a', 'e' => '#ffc94a' }]
}

MONSTERS.each { |name, (rows, colors)| bake("#{ROOT}/monsters/#{name}.png", rows, colors) }

# Bosses and the shopkeeper, from the design canvas.
MONSTERS2 = {
  'lich' => [%w[....o.o..o.o.... ....ococcoco.... ...occcccccco... ..ohhffffffhho.. ..ohffffffffho.. .ohfeeffffeefho. .ohfeeffffeefho. .ohffffooffffho. .ohhfofoofofhho. .ohhhffffffhhho. ohhhhhoffohhhhho ohhhhhhoohhhhhho ohhhhhhhhhhhhhho ohhhhhhhhhhhhhho .ohhohhhhhhohho. .oo.oooooooo.oo.],
             { 'o' => '#0a0304', 'c' => '#ffc94a', 'h' => '#9a3324', 'f' => '#f3d9c4', 'e' => '#ff4b3a' }],
  'pawnbroker' => [%w[.....oooooo..... .....okkkko..... .....okkkko..... ...oooooooooo... .....obbbbo..... ....obebbebo.... ....obbbbbbo.... ....obmmmmbo.... .....obbbbo..... ....obbbbbbo.... ...obbbbbbbbo... ...obbbbbbbbo... ..obbbbbbbbbbo.. ..obbbbbbbbbbo.. .oooooooooooooo. ................],
                   { 'o' => '#0a0304', 'k' => '#3a1512', 'b' => '#e8b48f', 'e' => '#0a0304', 'm' => '#a3221b' }]
}
MONSTERS2.each { |name, (rows, colors)| bake("#{ROOT}/monsters/#{name}.png", rows, colors) }

# Items and relic icons, 12 x 12. The first four are from the shop design.
ITEMS = {
  'scroll' => [%w[.oooooooooo. ofeeeeeeeefo .offffffffo. .ofoooooffo. .offffffffo. .ofoooooofo. .offffffffo. .ofooooffffo .offffffffo. ofeeeeeeeefo .oooooooooo. ............],
               { 'o' => '#0a0304', 'f' => '#f3d9c4', 'e' => '#ffc94a' }],
  'potion' => [%w[....oooo.... ....offo.... .....oo..... ....offo.... ...offffo... ..offffffo.. .offeeeeffo. .oeeeeeeeeo. .oeeheeeeeo. .oeeeeeeeeo. ..oeeeeeeo.. ...oooooo...],
               { 'o' => '#0a0304', 'f' => '#f3d9c4', 'e' => '#ff4b3a', 'h' => '#ffd0c8' }],
  'lantern' => [%w[....oooo.... ....o..o.... ...oooooo... ..offffffo.. ..ofeeeefo.. ..ofehhefo.. ..ofeeeefo.. ..ofeeeefo.. ..offffffo.. ...oooooo... ....oooo.... ............],
                { 'o' => '#0a0304', 'f' => '#9a3324', 'e' => '#ffc94a', 'h' => '#fff1a8' }],
  'flower' => [%w[............ ....o..o.... ...oeooeo... ..oeeeeeeo.. ..oeehheeo.. ...oeeeeo... ....oooo.... .....fo..... ...ofof..... ....ofof.... .....oo..... ............],
               { 'o' => '#0a0304', 'f' => '#9bd65a', 'e' => '#9bd65a', 'h' => '#f3d9c4' }],
  'heart' => [%w[............ ..oo....oo.. .offo..offo. ofhffooffffo ofhffffffffo offffffffffo .offffffffo. ..offffffo.. ...offffo... ....offo.... .....oo..... ............],
              { 'o' => '#0a0304', 'f' => '#ff4b3a', 'h' => '#ffb0a0' }],
  'coin' => [%w[............ ...oooooo... ..offffffo.. .ofhffffffo. .ofhfeefffo. .offfefffso. .offfefffso. .offeeefsso. ..offfffso.. ...oooooo... ............ ............],
             { 'o' => '#0a0304', 'f' => '#ffc94a', 'h' => '#fff1a8', 'e' => '#b87a10', 's' => '#d99a20' }],
  'feather' => [%w[.........oo. ........ofo. .......offo. ......offfo. .....offfo.. ....offfo... ...offfo.... ..offeo..... ..ofeo...... .oeo........ oeo......... o...........],
                { 'o' => '#0a0304', 'f' => '#ff8a3a', 'e' => '#ffc94a' }],
  'eye' => [%w[............ ............ ....oooo.... ..ooffffoo.. .offfeefffo. offfeheefffo offfeeeefffo .offfeefffo. ..ooffffoo.. ....oooo.... ............ ............],
            { 'o' => '#0a0304', 'f' => '#f3d9c4', 'e' => '#a3221b', 'h' => '#ffffff' }]
}
ITEMS.each do |name, (rows, colors)|
  raise "#{name}: 12 x 12" unless rows.size == 12 && rows.all? { |r| r.size == 12 }
  bake("#{ROOT}/items/#{name}.png", rows, colors)
end

puts "baked #{PIECE_ROLES.size * 2} pieces and #{MONSTERS.size} monsters into #{ROOT}"

# A soft vignette for the edges of the screen: white with alpha rising toward
# the corners, drawn tinted (black normally, red when you are hurt).
VW = 320
VH = 180
vignette = Array.new(VW * VH) do |i|
  x = (i % VW + 0.5) / VW * 2 - 1
  y = (i / VW + 0.5) / VH * 2 - 1
  d = Math.sqrt(x * x * 0.8 + y * y * 1.1)
  a = ((d - 0.55) / 0.75).clamp(0.0, 1.0)
  [255, 255, 255, (a * a * (3 - 2 * a) * 255).round]
end
png("#{ROOT}/fx/vignette.png", VW, VH, vignette)
