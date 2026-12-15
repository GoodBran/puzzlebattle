# Picks Echo-room puzzles from the Lichess puzzle database (CC0) and writes
# them in the miner's puzzle format to mygame/puzzles/echo.json.
#
#   curl -L -o lichess_src/lichess_db_puzzle.csv.zst https://database.lichess.org/lichess_db_puzzle.csv.zst
#   ruby tools/import_lichess.rb [lichess_src/lichess_db_puzzle.csv.zst]
#
# Each puzzle is tagged with the monster its trick feeds (the miner's motifs,
# from Lichess's themes), and only well-liked, often-played, settled puzzles
# are kept. They fall in one rating band per floor, so echoes get harder as
# the run goes down. The pick is deterministic: the same database gives the
# same file.
require 'json'
require 'zlib'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/chess/position'

SRC = ARGV[0] || File.expand_path('../lichess_src/lichess_db_puzzle.csv.zst', __dir__)
OUT = File.expand_path('../mygame/puzzles/echo.json', __dir__)
PER_BUCKET = 60

# floor => rating range
BANDS = [1100...1450, 1450...1800, 1800...2150].freeze

# The miner's order (tag.ts MONSTER_FOR): the first match wins.
MONSTER_FOR = [
  ['backRankMate', 'backRankSpecter', 'backRankMate'],
  ['smotheredMate', 'matingWraith', 'smotheredMate'],
  ['mate', 'matingWraith', 'mate'],
  ['fork', 'forkSpider', 'fork'],
  ['pin', 'pinSerpent', 'pin'],
  ['discoveredAttack', 'discoveryMimic', 'discoveredAttack'],
  ['hangingPiece', 'loosePieceGoblin', 'hangingPiece'],
  ['defensiveMove', 'panicImp', 'defense']
].freeze

def monster_for(themes)
  MONSTER_FOR.each { |theme, monster, _| return monster if themes.include?(theme) }
  'shadowOoze'
end

def motifs_for(themes)
  m = MONSTER_FOR.select { |theme, _, _| themes.include?(theme) }.map { |_, _, motif| motif }.uniq
  m.empty? ? ['advantage'] : m
end

def opening_name(tags)
  tag = tags.split(' ').last
  tag ? tag.tr('_', ' ') : nil
end

def convert(row)
  id, fen, moves, rating, _rd, _pop, plays, themes, url, openings = row
  themes = themes.split(' ')
  moves = moves.split(' ')
  start = Position.from_fen(fen)
  first = start.move_from_uci(moves[0])
  return nil unless first
  pos = start.play(first)
  # Every solution move must be legal in our rules, or the room would stall.
  check = pos
  moves[1..-1].each do |uci|
    m = check.move_from_uci(uci)
    return nil unless m
    check = check.play(m)
  end
  mate = themes.find { |t| t =~ /\AmateIn(\d)\z/ }
  kind = themes.include?('mate') ? 'mate' : themes.include?('defensiveMove') ? 'defense' : 'attack'
  {
    'id' => "lichess-#{id}",
    'source' => 'lichess',
    'lichessId' => id,
    'rating' => rating.to_i,
    'plays' => plays.to_i,
    'gameUrl' => url,
    'puzzleUrl' => "https://lichess.org/training/#{id}",
    'opening' => opening_name(openings.to_s),
    'fen' => pos.fen,
    'color' => pos.turn == 'w' ? 'white' : 'black',
    'lastMove' => moves[0],
    'solution' => moves[1..-1],
    'alsoAccepted' => [],
    'kind' => kind,
    'mateIn' => mate ? mate[/\d/].to_i : nil,
    'motifs' => motifs_for(themes),
    'monster' => monster_for(themes),
    'themes' => themes
  }
end

buckets = Hash.new { |h, k| h[k] = [] }
seen = 0
IO.popen(['zstd', '-dc', SRC]) do |io|
  io.gets # header
  io.each_line do |line|
    seen += 1
    row = line.chomp.split(',', -1)
    next if row.length < 9
    rating = row[3].to_i
    band = BANDS.index { |b| b.include?(rating) }
    next unless band
    next if row[4].to_i > 80 || row[5].to_i < 90 || row[6].to_i < 1000
    n = row[2].count(' ') + 1
    next if n < 2 || n > 6
    monster = monster_for(row[7].split(' '))
    b = buckets[[monster, band]]
    b << [Zlib.crc32(row[0]), row]
    if b.length > PER_BUCKET * 4
      b.sort_by!(&:first)
      b.slice!(PER_BUCKET * 2..-1)
    end
  end
end

puzzles = []
buckets.keys.sort.each do |(monster, band)|
  kept = 0
  buckets[[monster, band]].sort_by(&:first).each do |_, row|
    break if kept >= PER_BUCKET
    p = convert(row)
    next unless p
    p['floor'] = band
    puzzles << p
    kept += 1
  end
end

File.write(OUT, JSON.generate({ 'source' => 'Lichess puzzle database (CC0), https://database.lichess.org/#puzzles',
                                'bands' => BANDS.map { |b| [b.first, b.last] }, 'puzzles' => puzzles }))
counts = Hash.new(0)
puzzles.each { |p| counts[p['monster']] += 1 }
puts "read #{seen} puzzles, kept #{puzzles.length} in #{File.size(OUT) / 1024} KB"
counts.sort.each { |m, c| puts "  #{m}: #{c}" }
