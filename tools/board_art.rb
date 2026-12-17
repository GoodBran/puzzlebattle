# Static pixel art for BoardView. The centre is translucent so the wood,
# cut edges and shadows are the same on a normal or a highlighted square.
module BoardArt
  TILE = 32
  GRID = TILE * 8
  LEFT = 12
  TOP = 8
  WIDTH = GRID + 2 * LEFT
  HEIGHT = GRID + TOP + 11
  BRASS = {
    'o' => '#170b16', 's' => '#703325', 'm' => '#aa552b',
    'f' => '#dc8a35', 'l' => '#fac561', 'h' => '#fff5ab', 'r' => '#e63624',
    'p' => '#ff9b54', 'v' => '#8d1d2d'
  }
  CORNER = %w[
    ..oooooooooooooooooo
    .ohhhhhllllllfffooo.
    ohllllllffffffmo....
    ohlfffffffmmsso.....
    ohlfsoosfssooo......
    ohlsoprosso.........
    olforrvosso.........
    olfsovvosmo.........
    olffsoosfmo.........
    olfmffflmo..........
    olfmlfmmo...........
    olfmsmmo............
    olfmsso.............
    offmso..............
    ofmso...............
    ofmo................
    omo.................
    oo..................
  ]

  # The light hits the boards from the upper left. Paint long, broken
  # streaks along the grain and reserve the strongest tones for the bevel.
  def self.tile(rng)
    grain = Array.new(TILE) { Array.new(TILE, 0) }
    21.times do
      y = rng.rand(TILE)
      x = rng.rand(-8...TILE)
      level = rng.rand(5..15) * (rng.rand(2).zero? ? -1 : 1)
      rng.rand(3..21).times do |n|
        y += rng.rand(-1..1) if rng.rand(11).zero?
        grain[y][x + n] = level if y.between?(1, TILE - 2) && (x + n).between?(1, TILE - 2)
      end
    end
    grain.each_with_index do |line, y|
      line.each_with_index do |tone, x|
        tone += (TILE / 2 - y) / 3
        tone += 36 if y.zero?
        tone += 19 if x.zero?
        tone -= 40 if y == TILE - 1
        tone -= 18 if x == TILE - 1
        line[x] = tone.positive? ? [255, 245, 204, tone] : [53, 14, 32, -tone]
      end
    end
    grain
  end

  def self.table
    # Inset rails, with a dark slot left for the coordinate lettering.
    grid = Array.new(HEIGHT) { Array.new(WIDTH, hex('#2d1520')) }
    rails = %w[#140b12 #af6338 #70312a].map { |c| hex(c) }
    grid.each_with_index do |line, y|
      line.each_index do |x|
        dx = [x, WIDTH - 1 - x].min
        dy = [y, HEIGHT - 1 - y].min
        edge = [dx, dy].min
        inner = [dx - LEFT, y - TOP, TOP + GRID - 1 - y].min
        line[x] = rails[edge] if edge < rails.size
        line[x] = hex('#955033') if inner == -2
        line[x] = hex('#180917') if inner == -1
      end
    end

    (16...WIDTH - 16).each { |x| grid[3][x] = hex('#81402b') }
    [0, -14, 14].each do |offset|
      radius = offset == 0 ? 3 : 1
      (-radius..radius).each do |y|
        span = radius - y.abs
        (-span..span).each do |x|
          ch = (x.abs + y.abs == radius) ? (y <= 0 ? 'l' : 'm') : (y < 0 ? 'p' : 'r')
          grid[3 + y][WIDTH / 2 + x + offset] = hex(BRASS.fetch(ch))
        end
      end
    end
    CORNER.each_with_index do |row, y|
      row.chars.each_with_index do |ch, x|
        next if ch == '.'
        pixel = hex(BRASS.fetch(ch))
        [y, HEIGHT - y - 1].each { |j| grid[j][x] = grid[j][WIDTH - x - 1] = pixel }
      end
    end

    rng = Random.new(18)
    8.times do |row|
      8.times do |col|
        tile(rng).each_with_index do |line, j|
          grid[TOP + TILE * row + j][LEFT + TILE * col, TILE] = line
        end
      end
    end
    png("#{ROOT}/board/table.png", WIDTH, HEIGHT, grid.flatten(1))
  end

  def self.bake_all
    table
    grade_badges
    # A short, soft-edged shadow underneath the base, independent of the
    # height of the piece above the board.
    shadow = Array.new(28 * 6) do |i|
      dist = ((i % 28 - 13.5) / 14)**2 + ((i / 28 - 2.5) / 3)**2
      [26, 8, 25, (150 * (1 - dist).clamp(0, 1)).round]
    end
    png("#{ROOT}/board/shadow.png", 28, 6, shadow)
    # Paired dark and bright edges stay visible on both square colours.
    # A solid dot is an empty landing square. The separated arcs leave
    # even the widest pieces visible inside a capture target.
    mask('move') do |x, y|
      r = Math.sqrt(x * x + y * y)
      if r < 3.5 then '#311427bc'
      elsif r < 4.6 then '#fff3b5b0'
      end
    end
    mask('capture') do |x, y|
      next if x.abs < 5 || y.abs < 5
      r = Math.sqrt(x * x + y * y)
      if r.between?(14.5, 16.4) then '#39142ae0'
      elsif r.between?(13.6, 17.3) then '#ffed9ccb'
      end
    end
    mask('focus') do |x, y|
      edge, span = [x.abs, y.abs].minmax
      next if edge < 9.5 || span < 13.5
      if span == 13.5 || span == 15.5 then '#75331d'
      elsif edge >= 10.5 then '#fff9c2'
      else '#ffb731'
      end
    end
  end

  # Round enamel pins. The dark symbols stay legible over both armies,
  # including when colour alone is hard to distinguish.
  PIN = %w[
    .....ooooo.....
    ...oohhhhhoo...
    ..ohhfffffhho..
    .ohfffffffffho.
    .ohfffffffffso.
    ohfffffffffffso
    ohfffffffffffso
    ohfffffffffffso
    ohfffffffffffso
    osfffffffffffso
    .osfffffffffso.
    .osfffffffffso.
    ..ossfffffsso..
    ...oosssssoo...
    .....ooooo.....
  ]
  GRADES = {
    brilliant: %w[52e5de c5fff4 158b96],
    best: %w[b2e76a f8ffbd 609333],
    excellent: %w[76e6a1 d2ffcf 298361],
    good: %w[99ccff dff9ff 547cc0],
    inaccuracy: %w[ffc94a fff3a1 c67a24],
    mistake: %w[ff9242 ffd39d be4621],
    blunder: %w[ff6350 ffbaa2 be2839]
  }

  def self.grade_badges
    bang = %w[xx xx xx xx xx .. xx xx]
    question = %w[.xxx. xx.xx ...xx ..xx. ..xx. ..... ..xx. ..xx.]
    symbols = {
      brilliant: bang.map { |row| row + '..' + row },
      best: %w[....x.... ...xxx... ...xxx... xxxxxxxxx .xxxxxxx. ..xxxxx.. ..xxxxx.. .xxx.xxx. .x.....x.],
      excellent: %w[xxx xxx xxx xxx .x. ... xxx xxx],
      good: %w[.......xx ......xxx .....xxx. xx..xxx.. xxxxxx... .xxxx.... ..xx.....],
      inaccuracy: question.zip(bang).map { |q, b| q + '.' + b },
      mistake: question,
      blunder: question.map { |row| row + '.' + row }
    }
    symbols.each do |grade, glyph|
      rows = PIN.map(&:dup)
      x = (15 - glyph.first.length) / 2
      y = (15 - glyph.length) / 2
      glyph.each_with_index do |row, j|
        row.chars.each_with_index { |c, i| rows[y + j][x + i] = c if c == 'x' }
      end
      face, shine, shade = GRADES.fetch(grade)
      ink = '#160d1c'
      bake("#{ROOT}/board/grades/#{grade}.png", rows,
           'o' => ink, 'x' => ink, 'h' => shine, 'f' => face, 's' => shade)
    end
  end

  def self.mask(name)
    pixels = Array.new(TILE * TILE) do |index|
      color = yield(index % TILE - 15.5, index / TILE - 15.5)
      color ? hex(color) : [0, 0, 0, 0]
    end
    png("#{ROOT}/board/#{name}.png", TILE, TILE, pixels)
  end
end
