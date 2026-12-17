# One trip down the dungeon: three floors, each a branching map of rooms
# that ends in a boss. The run holds everything that resets when it ends:
# hearts, gold, items, relics and which puzzles were used. Plain Ruby, so
# tools/test_run.rb checks it headless. Puzzles are the miner's Hashes.

require 'app/dungeon/route.rb'

MONSTER_NAMES = {
  'backRankSpecter' => 'Back-Rank Specter', 'matingWraith' => 'Mating Wraith', 'forkSpider' => 'Fork Spider',
  'pinSerpent' => 'Pin Serpent', 'discoveryMimic' => 'Discovery Mimic', 'loosePieceGoblin' => 'Loose-Piece Goblin',
  'panicImp' => 'Panic Imp', 'hourglassGolem' => 'Hourglass Golem', 'shadowOoze' => 'Shadow Ooze'
}

class Run
  FLOORS = 3
  START_HP = 4
  LAST_COL = 5 # column 0 is the entrance, 1-4 are rooms, 5 is the boss
  GOLD = { ghost: 20, echo: 15, elite: 45, boss: 70, shrine: 0 }
  FIRST_TRY_BONUS = 5
  STREAK_REWARD = 3
  ROOM_TYPES = {
    start: { glyph: '^', name: 'Entrance', color: :good, desc: '' },
    ghost: { glyph: '!', name: 'Ghost', color: :danger, desc: 'Solve the position to banish this monster.' },
    echo: { glyph: '~', name: 'Echo', color: :paper, desc: 'Spot the same trick in a different game.' },
    elite: { glyph: '*', name: 'Elite', color: :inner, desc: 'The hardest ghost on this floor. Pays a relic.' },
    shop: { glyph: '$', name: 'Shop', color: :gold, desc: 'The Pawnbroker sells hints, potions and charms.' },
    shrine: { glyph: '+', name: 'Shrine', color: :good, desc: 'Solve one calmly to heal. Mistakes cost nothing here.' },
    boss: { glyph: 'B', name: 'Boss', color: :danger, desc: '' }
  }
  FLOOR_NAMES = {
    'loosePieceGoblin' => 'Hanging Pieces', 'forkSpider' => 'Forks', 'pinSerpent' => 'Pins',
    'backRankSpecter' => 'the Back Rank', 'matingWraith' => 'Mating Nets', 'discoveryMimic' => 'Discoveries',
    'panicImp' => 'Panic', 'shadowOoze' => 'Quiet Killers', 'hourglassGolem' => 'Time Trouble'
  }
  SHOP_ITEMS = [
    { id: 'hint', name: 'Hint scroll', desc: 'Shows the piece to move.', price: 25, icon: 'scroll' },
    { id: 'undo', name: 'Undo potion', desc: 'Cancels one mistake.', price: 40, icon: 'potion' },
    { id: 'heart', name: 'Heart', desc: 'Heal 1 heart.', price: 50, icon: 'heart' }
  ]

  attr_reader :hp, :max_hp, :gold, :items, :relics, :floors, :floor_index, :node, :path, :state, :stats, :missed, :route

  def initialize(data, seed, saved = nil)
    @rng = Rng.new(seed)
    @puzzles = data['puzzles'] || []
    # Lichess puzzles with the same tricks (puzzles/echo.json), for Echo rooms.
    @echoes = data['echoes'] || []
    @bundled = data['bundled'] && !@echoes.empty?
    @web = data['web']
    if saved
      # A different player can import games while this checkpoint is paused.
      # Web saves from before importing was supported always used the built-in set.
      if @web
        @puzzles = saved['web_puzzles'] || @echoes
        @bundled = !saved['web_puzzles']
      end
      restore(saved)
      return
    end
    @used = {}
    @hp = START_HP
    @max_hp = START_HP
    @gold = 0
    @items = { 'hint' => 2, 'undo' => 1 }
    @relics = []
    @phoenix_used = false
    @missed = []
    @last_monster = nil
    @state = :map
    @stats = { rooms: 0, puzzles: 0, first_try: 0, streak: 0, best_streak: 0, best: nil, floors: 0 }
    themes = monster_order
    themes = @rng.shuffle(themes) if @bundled
    # Save personal positions for the first Ghost rooms, even for tiny imports.
    reserved = @web && !@bundled && !@echoes.empty? ? @puzzles.first(6) : []
    reserved.each { |p| @used[p['id']] = true }
    bosses = plan_bosses(data['bosses'] || [], themes)
    reserved.each { |p| @used.delete(p['id']) }
    @floors = []
    FLOORS.times do |i|
      theme = themes.empty? ? nil : themes[i % themes.length]
      @floors << build_floor(i, theme, bosses[i])
    end
    @floor_index = 0
    enter_floor
  end

  # Keep the generated floors and selected puzzles even if the player
  # refreshes their puzzle library before continuing.
  def save_data
    saved = {
      rng: @rng.state, floors: @floors, floor: @floor_index, path: @path, pins: @route.pins,
      hp: @hp, max_hp: @max_hp, gold: @gold, items: @items, relics: @relics,
      phoenix_used: @phoenix_used, stats: @stats, state: @state, missed: @missed,
      last_monster: @last_monster, used: @used
    }
    saved[:web_puzzles] = @puzzles if @web && !@bundled
    saved
  end

  def self.resume(data, saved)
    new(data, saved['rng'], saved)
  end

  def floor
    @floors[@floor_index]
  end

  def relic?(id)
    @relics.include?(id)
  end

  def won?
    @state == :won
  end

  def lost?
    @state == :lost
  end

  # ---- the map ----

  def node_info(id)
    floor[:nodes][id]
  end

  def available
    current = node_info(@node)
    floor[:edges].select { |a, _| a == @node }.map { |_, b| b }.select { |b| node_info(b)[:col] == current[:col] + 1 }
  end

  # :here, :done, :next, :skip (a column you have passed) or :later
  def node_state(id)
    return :here if id == @node
    return :done if @path.include?(id)
    return :next if available.include?(id)
    @route.reachable?(id) ? :later : :skip
  end

  def edge_taken?(a, b)
    i = @path.index(a)
    i && @path[i + 1] == b
  end

  # Walks into a room next to you and says what is in it.
  def enter(id)
    return nil unless @state == :map && available.include?(id)
    @node = id
    @path << id
    @route.walk(id)
    @stats[:rooms] += 1
    build_room(node_info(id)[:type], id)
  end

  # What is in a room of this type on this floor (puzzles are taken now).
  def build_room(type, id = nil)
    room = { type: type, node: id, floor: @floor_index }
    case type
    when :ghost then room[:puzzles] = [pick_puzzle(floor[:theme])]
    when :echo then room[:puzzles] = [pick_echo(@last_monster || floor[:theme])]
    when :elite then room[:puzzles] = [pick_elite(floor[:theme])]
    when :shrine then room[:puzzles] = [pick_shrine]
    when :boss
      room[:puzzles] = floor[:boss][:puzzles]
      room[:boss] = floor[:boss]
    when :shop
      stock = floor[:stock]
      if stock.any? { |item| item[:relic] && relic?(item[:relic]) && !item[:sold] }
        stock = floor[:stock] = build_stock
      end
      room[:stock] = stock
    end
    room
  end

  # ---- in a room ----

  # A wrong move. Returns what took the blow: :free (Second Wind), :undo (a
  # potion), :hurt (a heart), :phoenix (fell and rose again) or :dead.
  def wrong_move!(wrong_so_far)
    @stats[:streak] = 0
    return :free if relic?('second_wind') && wrong_so_far == 0
    if @items['undo'] > 0
      @items['undo'] -= 1
      return :undo
    end
    @hp -= 1
    return :hurt if @hp > 0
    if relic?('phoenix') && !@phoenix_used
      @phoenix_used = true
      @hp = 2
      return :phoenix
    end
    @state = :lost
    :dead
  end

  def miss(puzzle)
    @missed << puzzle unless @missed.include?(puzzle)
  end

  def use_hint!
    return false unless @items['hint'] > 0
    @items['hint'] -= 1
    true
  end

  # Count boss phases individually, even if a later phase ends the run.
  def record_solve(puzzle, type, first_try, seconds)
    @stats[:puzzles] += 1
    @last_monster = puzzle['monster']
    return false unless first_try
    @stats[:first_try] += 1
    @stats[:streak] += 1
    @stats[:best_streak] = [@stats[:streak], @stats[:best_streak]].max
    best = @stats[:best]
    if type != :shrine && (best.nil? || seconds < best[:seconds])
      @stats[:best] = { seconds: seconds, puzzle: puzzle, type: type }
    end
    return false unless (@stats[:streak] % STREAK_REWARD).zero?
    @items['hint'] += 1
    true
  end

  def payout(type, first_try = false)
    gold = GOLD[type] || 0
    gold += FIRST_TRY_BONUS if first_try && gold > 0
    gold *= 2 if type == :echo && relic?('echo_scroll')
    gold = (gold * 3 / 2.0).to_i if relic?('gold_tooth')
    gold
  end

  # Complete a room in one call in simulations, or claim its rewards after
  # each phase has been recorded during live play.
  def finish_room(room, first_try, seconds)
    (room[:puzzles] || []).each { |p| record_solve(p, room[:type], first_try, seconds) }
    claim_room(room, first_try)
  end

  def claim_room(room, first_try)
    type = room[:type]
    gold = payout(type, first_try)
    @gold += gold
    heal = 0
    heal = relic?('mending') ? 2 : 1 if type == :shrine
    heal = 1 if type == :boss
    heal = heal!(heal)
    offer = type == :elite || type == :boss ? relic_offer(3) : []
    if type == :boss
      @stats[:floors] += 1
      @state = @floor_index == FLOORS - 1 ? :won : :cleared
    end
    { gold: gold, heal: heal, relics: offer }
  end

  # After a boss: down the stairs to the next floor.
  def next_floor!
    return unless @state == :cleared
    @floor_index += 1
    @state = :map
    enter_floor
  end

  def heal!(n)
    before = @hp
    @hp = [@hp + n, @max_hp].min
    @hp - before
  end

  def take_relic(id)
    return false if relic?(id) || RELICS[id].nil?
    @relics << id
    if id == 'iron_heart'
      @max_hp += 1
      heal!(1)
    end
    true
  end

  def relic_offer(n)
    @rng.shuffle(RELICS.keys.reject { |id| relic?(id) }).first(n)
  end

  # ---- the shop ----

  def shop_status(item)
    return :sold if item.nil? || item[:sold] || (item[:relic] && relic?(item[:relic]))
    return :empty if item[:id] == 'trade' && @items['hint'].zero?
    return :full if item[:id] == 'heart' && @hp >= @max_hp
    return :poor if item[:price] > @gold
    :ok
  end

  def buy(stock, i)
    item = stock[i]
    status = shop_status(item)
    return status unless status == :ok
    @gold -= item[:price]
    if item[:relic]
      take_relic(item[:relic])
      item[:sold] = true
    elsif item[:id] == 'heart'
      heal!(1)
    elsif item[:id] == 'trade'
      @items['hint'] -= 1
    else
      @items[item[:id]] += 1
    end
    :ok
  end

  private

  def restore(saved)
    @hp, @max_hp, @gold = saved['hp'], saved['max_hp'], saved['gold']
    @items, @relics, @phoenix_used = saved['items'], saved['relics'], saved['phoenix_used']
    @missed, @last_monster, @used = saved['missed'], saved['last_monster'], saved['used']
    @state = saved['state'].to_sym
    @stats = RunSave.fields(saved['stats'])
    if @stats[:best]
      best = RunSave.fields(@stats[:best])
      best[:type] = best[:type].to_sym
      @stats[:best] = best
    end
    @floor_index = saved['floor']
    @floors = saved['floors'].map do |raw|
      f = RunSave.fields(raw)
      f[:boss] = RunSave.fields(f[:boss])
      f[:stock] = f[:stock].map { |item| RunSave.fields(item) }
      f[:nodes] = {}
      raw['nodes'].each do |id, record|
        node = RunSave.fields(record)
        node[:type] = node[:type].to_sym
        raise 'Unknown room' unless ROOM_TYPES[node[:type]]
        f[:nodes][id] = node
      end
      f
    end
    raise 'Invalid floor' unless @floors.length == FLOORS && @floor_index.between?(0, FLOORS - 1)
    raise 'Invalid inventory' unless @hp.between?(0, @max_hp) && @gold >= 0 && @relics.all? { |id| RELICS[id] }
    enter_floor
    raise 'Missing entrance' unless saved['path'].first == @node
    # Walking the route directly avoids drawing puzzles or taking rewards again.
    saved['path'].drop(1).each do |id|
      raise 'Invalid path' unless available.include?(id)
      @path << id
      @node = id
      @route.walk(id)
    end
    saved['pins'].each { |id| @route.toggle(id) }
  end

  def enter_floor
    @node = 'c0l1'
    @path = ['c0l1']
    @route = FloorRoute.new(floor, @node)
  end

  # Monsters, most puzzles first.
  def monster_order
    counts = {}
    @puzzles.each do |p|
      m = p['monster']
      counts[m] = (counts[m] || 0) + 1 if m
    end
    counts.keys.sort_by { |m| [-counts[m], m] }
  end

  # The bosses for floors 1-3, weakest first. Missing ones become guardians
  # of the floor's theme monster. Their puzzles are set aside now.
  def plan_bosses(list, themes)
    real = list.sort_by { |b| [b['losses'] || 0, b['name'].to_s] }
    real = real.last(FLOORS)
    plans = []
    (FLOORS - real.length).times do |i|
      theme = themes.empty? ? nil : themes[i % themes.length]
      plans << { name: "The Elder #{MONSTER_NAMES[theme] || 'Ghost'}", guardian: true, monster: theme,
                 about: 'A guardian grown from your most common mistake.' }
    end
    real.each do |b|
      side = b['color'] == 'black' ? 'Black' : 'White'
      plans << { name: b['name'], guardian: false, family: b['openingFamily'], color: b['color'],
                 losses: b['losses'], ids: b['puzzleIds'] || [],
                 about: "Made from #{b['losses']} losses with #{side} in the #{b['openingFamily']}." }
    end
    # Real bosses take their opening's puzzles before guardians take any.
    order = (0...plans.length).sort_by { |i| [plans[i][:guardian] ? 1 : 0, i] }
    order.each do |i|
      theme = themes.empty? ? nil : themes[i % themes.length]
      plans[i][:puzzles] = boss_puzzles(plans[i], theme, i)
    end
    plans
  end

  def boss_puzzles(plan, theme, level)
    picked = []
    unless plan[:guardian]
      wanted = @puzzles.select do |p|
        plan[:ids].include?(p['id']) || (p['openingFamily'] == plan[:family] && p['color'] == plan[:color])
      end
      wanted = wanted.reject { |p| @used[p['id']] }
      wanted = wanted.sort_by { |p| [-p['solution'].length, -drop(p), p['id']] }
      picked = wanted.first(3)
    end
    picked.each { |p| @used[p['id']] = true }
    while picked.length < 3
      p = pick_puzzle(plan[:monster] || theme, level)
      break unless p
      break if picked.include?(p)
      picked << p
    end
    # Phase 3 is the longest line.
    picked.sort_by { |p| [p['solution'].length, drop(p)] }
  end

  def drop(p)
    (p['winBefore'] || 0).to_f - (p['winAfter'] || 0).to_f
  end

  def build_floor(index, theme, boss)
    nodes = {}
    edges = []
    cols = []
    add = lambda do |col, lane, type|
      id = "c#{col}l#{lane}"
      nodes[id] = { id: id, col: col, lane: lane, type: type }
      id
    end
    cols << [add.call(0, 1, :start)]
    (1..4).each do |c|
      lanes = @rng.pick([[0, 2], [0, 1], [1, 2], [0, 1, 2], [0, 1, 2]])
      cols << lanes.map { |l| add.call(c, l, :ghost) }
    end
    cols << [add.call(LAST_COL, 1, :boss)]
    nodes[cols[1].last][:type] = :echo unless @echoes.empty?
    LAST_COL.times do |c|
      from = cols[c]
      to = cols[c + 1]
      from.each do |a|
        to.each do |b|
          near = (nodes[a][:lane] - nodes[b][:lane]).abs <= 1
          edges << [a, b] if near || from.length == 1 || to.length == 1
        end
      end
      to.each do |b|
        next if edges.any? { |e| e[1] == b }
        edges << [from.min_by { |a| (nodes[a][:lane] - nodes[b][:lane]).abs }, b]
      end
      from.each do |a|
        next if edges.any? { |e| e[0] == a }
        edges << [a, to.min_by { |b| (nodes[a][:lane] - nodes[b][:lane]).abs }]
      end
    end
    # One shop, one shrine and one elite per floor; the rest are ghosts and echoes.
    shop = @rng.pick(cols[2] + cols[3])
    shrine = @rng.pick((cols[3] + cols[4]).reject { |id| id == shop })
    elite = @rng.pick((cols[2] + cols[3] + cols[4]).reject { |id| id == shop || id == shrine })
    (cols[2] + cols[3] + cols[4]).each do |id|
      nodes[id][:type] = if id == shop then :shop
                         elsif id == shrine then :shrine
                         elsif id == elite then :elite
                         elsif @rng.chance(0.4) then :echo
                         else :ghost
                         end
    end
    name = theme ? "Crypt of #{FLOOR_NAMES[theme] || MONSTER_NAMES[theme]}" : 'The Crypt'
    { index: index, theme: theme, name: name, boss: boss, nodes: nodes, edges: edges, stock: build_stock }
  end

  def build_stock
    stock = SHOP_ITEMS.map(&:dup)
    relic_offer(2).each do |id|
      r = RELICS[id]
      stock << { id: 'relic', relic: id, name: r[:name], desc: r[:desc], icon: r[:icon],
                 price: r[:rarity] == 'RARE' ? 150 : 110 }
    end
    stock << { id: 'trade', name: 'Sell a scroll', desc: 'Trade one hint for gold.', price: -15, icon: 'coin' }
    stock
  end

  # An unused puzzle, of the monster if one is left; reuses old ones only
  # when every puzzle has been played.
  def fresh_puzzles(level)
    unless @bundled
      fresh = @puzzles.reject { |p| @used[p['id']] }
      return fresh unless fresh.empty?
    end
    @echoes.select { |p| p['floor'] == level && !@used[p['id']] }
  end

  def pick_puzzle(monster, level = @floor_index)
    fresh = fresh_puzzles(level)
    pool = fresh.select { |p| p['monster'] == monster }
    pool = fresh if pool.empty?
    pool = @puzzles if pool.empty?
    p = @rng.pick(pool)
    @used[p['id']] = true if p
    p
  end

  # An Echo: someone else's game with the same trick, as hard as this floor.
  # Without the Lichess set it is another of your own puzzles.
  def pick_echo(monster)
    fresh = @echoes.reject { |p| @used[p['id']] }
    here = fresh.select { |p| p['floor'] == @floor_index }
    pool = here.select { |p| p['monster'] == monster }
    pool = here if pool.empty?
    return pick_puzzle(monster) if pool.empty?
    p = @rng.pick(pool)
    @used[p['id']] = true
    p
  end

  def pick_elite(monster)
    fresh = fresh_puzzles(@floor_index)
    long = fresh.select { |p| p['solution'].length > 1 }
    pool = long.select { |p| p['monster'] == monster }
    pool = long if pool.empty?
    if pool.empty?
      pool = fresh.sort_by { |p| [-drop(p), p['id']] }.first(3)
    end
    return pick_puzzle(monster) if pool.empty?
    p = @rng.pick(pool)
    @used[p['id']] = true
    p
  end

  def pick_shrine
    @missed.empty? ? pick_puzzle(nil) : @missed.shift
  end
end
