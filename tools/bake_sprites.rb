# Bakes the SVG chess pieces and pixel art into PNGs under mygame/sprites/.
# Run: ruby tools/bake_sprites.rb [preview.png] (requires rsvg-convert).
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

require_relative 'chess_art'
require_relative 'board_art'
ChessArt.bake_pieces(ARGV[0])
BoardArt.bake_all

MONSTERS = {
  'ghost' => [%w[................ .....oooooo..... ....offffffo.... ...offffffffo... ..offffffffffo.. ..offeefffeefo.. ..offeefffeefo.. ..offffffffffo.. ..offfoooofffo.. ..offffffffffo.. ..offffffffsso.. ..offffffffsso.. ..offffffsssso.. ..offo.offo.oo.. ..oo....oo...... ................],
              { 'o' => '#0a0304', 'f' => '#cfe7e3', 's' => '#8fb3ae', 'e' => '#ff4b3a' }],
  'spider' => [%w[................ ..s..........s.. ...s..oooo..s... ....soffffos.... ..sssoeffeosss.. .s..offffffo..s. ...sohfffffos... ..s.ohffffso.s.. .s..sofffsos..s. ...s..oooo..s... ..s..........s.. ..s..........s.. ................ ................ ................ ................],
               { 'o' => '#0a0304', 'f' => '#b99ad6', 'e' => '#ff4b3a', 's' => '#8462ae', 'h' => '#ebd2ff' }],
  'goblin' => [%w[................ ................ ..oo........oo.. ..ofoooooooofo.. ...offffffffo... ...ofeffffefo... ...offffffffo... ...offoooooffo.. ....offffffo.... ...offffffffo... ..offffffffffo.. ..offo....offo.. ..oo......oo.... ................ ................ ................],
               { 'o' => '#0a0304', 'f' => '#9bd65a', 'e' => '#ff4b3a' }],
  'serpent' => [%w[................ .........oooo... ........offffo.. ........ofeffo.. .........offo... ....oooo..ffo... ...offffo.offo.. ..offoofffffo... ..ofo..offfo.... ..offo.......... ...offoooooo.... ....offffffffo.. .....oooooooo... ................ ................ ................],
                { 'o' => '#0a0304', 'f' => '#e6a23c', 'e' => '#ff4b3a' }],
  'imp' => [%w[................ ...o........o... ...oo......oo... ...ofoooooofo... ....offffffo.... ...ofeffffefo... ...offffffffo... ...offoffoffo... ....offffffo.... .....oooooo..... ....offffffo.... ...ofo.ff.ofo... ...oo..oo..oo... ................ ................ ................],
            { 'o' => '#0a0304', 'f' => '#ff6b5a', 'e' => '#ffc94a' }]
}

# The remaining four tactical monsters and a coiled dragon boss.
MONSTERS.merge!({
  'mimic' => [%w[
    ................
    ................
    ...oooooooooo...
    ..ohffffffffso..
    .ohfffeffefffso.
    .offfeeffeeffso.
    .oggggggggggggo.
    .o.w.ww..ww.w.o.
    .o....rrrr....o.
    .o..w.rrrr.w..o.
    .oggggrrrrggggo.
    .offffsrrsfffso.
    .osssssssssssso.
    ..oo........oo..
    ................
    ................
  ], { 'f' => '#b34e28', 's' => '#73293c', 'e' => '#ffe46b', 'g' => '#ed952c',
       'o' => '#140813', 'h' => '#ffc47b', 'w' => '#fff9c5', 'r' => '#e94160' }],
  'ooze' => [%w[
    ................
    .........hh.....
    .........ff.....
    .....h..........
    .......ooo......
    .....ohhhffo....
    ....ohffffffo...
    ...ohhfffffsso..
    ...ohffsfffsoo..
    ..ohffoeeoffso..
    ..offfoeeoffsso.
    .offffsooofffso.
    .offssffffsssso.
    osssssssssssssso
    .ooooo.oooooooo.
    ................
  ], { 'f' => '#9251bf', 's' => '#5b338f', 'h' => '#e29ef8', 'e' => '#b7ff88', 'o' => '#1a0c23' }],
  'wraith' => [%w[
    .....o....o.....
    ....oh....ho....
    ....ohoooohs....
    ...ohhfffffso...
    ..ohffssssffso..
    ..ohfsoooosfso..
    ..ofsoeooeosso..
    ..ofsooooogsso..
    .ohffsoooosfso..
    .ohfffseesffsso.
    ohffsfssssfsfsso
    ofsosffsfffsosso
    .so.ossfssso.os.
    .o..oosssoso..o.
    ....o.os..so....
    .......o........
  ], { 'h' => '#b3fff6', 'f' => '#4db4c7', 's' => '#35649b', 'e' => '#ffcb59', 'o' => '#190e25', 'g' => '#e4515a' }],
  'golem' => [%w[
    ................
    .....oooooo.....
    ....ohhhhhso....
    ....offfffsso...
    ....oeeoeeoso...
    ..oooffffffooo..
    .ohhssggggsshho.
    ohffofgeegfoffso
    ofssosgoogsossso
    ossoofgeegfoosso
    ohffosggggsoffso
    offsoooooooofsso
    .oo.offsosso.oo.
    ...ohffsofhso...
    ...ooooo.oooo...
    ................
  ], { 'h' => '#e0d2b0', 'f' => '#a07878', 's' => '#644459', 'g' => '#dc743e', 'e' => '#ffdd58', 'o' => '#130914' }],
  'wyrm' => [%w[
    .....g.....g....
    ....sg....go....
    ....sgghhhgo....
    ...ohhffffso..s.
    ..ohheeeffso.ss.
    .ohfffffsfsoffs.
    .ofsooooffsoffo.
    ..og.ogosffofo..
    .......osffoo...
    ...oooohffso..h.
    ..ohhhfffso..oh.
    .ohffsssoo..ofo.
    .offsoooooooffo.
    ..offffffffsso..
    ...oossssssoo...
    .....oooooo.....
  ], { 'h' => '#9fe796', 'f' => '#49b08a', 's' => '#286277', 'g' => '#ffe08a', 'e' => '#ff6d3a', 'o' => '#150c1a' }]
})

MONSTERS.each do |name, (rows, colors)|
  raise "#{name}: 16 x 16" unless rows.size == 16 && rows.all? { |r| r.size == 16 }
  bake("#{ROOT}/monsters/#{name}.png", rows, colors)
end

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

puts "baked #{ChessArt::PIECES.size * 2} pieces and #{MONSTERS.size + MONSTERS2.size} monsters into #{ROOT}"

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

# Soft light for the torches, portraits and room markers. Tint at draw time.
glow = Array.new(64 * 64) do |i|
  dx = (i % 64 - 31.5) / 32
  dy = (i / 64 - 31.5) / 32
  intensity = [0.0, 1.0 - dx * dx - dy * dy].max
  [255, 255, 255, (intensity**3 * 255).round]
end
png("#{ROOT}/fx/glow.png", 64, 64, glow)

# A right-pointing arrowhead with a full-height base.
head = Array.new(32 * 32) do |i|
  [255, 255, 255, (i / 32 - 15.5).abs * 2 + i % 32 < 32 ? 255 : 0]
end
png("#{ROOT}/fx/arrow.png", 32, 32, head)
