# Dungeon run checks, headless: the map, the bosses, puzzles, hearts and the shop.
# Run: ruby tools/test_run.rb
require 'minitest/autorun'
require 'json'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/dungeon/rng'
require 'app/dungeon/relics'
require 'app/dungeon/run'
require 'app/run_save'

class RunTest < Minitest::Test
  # 30 made-up puzzles: three monsters, two openings, a few multi-move lines.
  def data
    monsters = %w[forkSpider pinSerpent loosePieceGoblin]
    puzzles = (0...30).map do |i|
      { 'id' => "p#{i}", 'monster' => monsters[i % 3], 'solution' => i % 7 == 0 ? %w[a b c] : %w[a],
        'openingFamily' => i < 10 ? 'Kings Gambit' : 'French Defense', 'color' => i < 10 ? 'white' : 'black',
        'winBefore' => 0.9, 'winAfter' => 0.3 + i / 100.0 }
    end
    bosses = [
      { 'name' => 'The Kings Gambit Lich', 'openingFamily' => 'Kings Gambit', 'color' => 'white', 'losses' => 19, 'puzzleIds' => %w[p1 p2] },
      { 'name' => 'The French Wyrm', 'openingFamily' => 'French Defense', 'color' => 'black', 'losses' => 17, 'puzzleIds' => [] }
    ]
    { 'puzzles' => puzzles, 'bosses' => bosses }
  end

  def walk_to_boss(run)
    rooms = []
    loop do
      nxt = run.available
      break if nxt.empty?
      id = nxt.first
      rooms << run.enter(id)
      break if run.node_info(id)[:type] == :boss
    end
    rooms
  end

  def test_maps_are_connected_and_have_each_special_room_once
    20.times do |seed|
      run = Run.new(data, seed + 1)
      run.floors.each do |f|
        types = f[:nodes].values.map { |n| n[:type] }
        %i[shop shrine elite boss start].each { |t| assert_equal 1, types.count(t), "seed #{seed} #{t}" }
        f[:nodes].each_value do |n|
          next if n[:type] == :start
          assert f[:edges].any? { |_, b| b == n[:id] }, "#{n[:id]} has no way in"
          next if n[:type] == :boss
          assert f[:edges].any? { |a, _| a == n[:id] }, "#{n[:id]} has no way out"
        end
        f[:edges].each { |a, b| assert_equal f[:nodes][a][:col] + 1, f[:nodes][b][:col] }
      end
    end
  end

  def test_same_seed_same_run
    a = Run.new(data, 42)
    b = Run.new(data, 42)
    assert_equal a.floors.map { |f| f[:edges] }, b.floors.map { |f| f[:edges] }
    assert_equal walk_to_boss(a).map { |r| (r[:puzzles] || []).map { |p| p['id'] } },
                 walk_to_boss(b).map { |r| (r[:puzzles] || []).map { |p| p['id'] } }
  end

  def test_resume_preserves_the_generated_dungeon_and_future_draws
    input = data
    input['bosses'].last['name'] = "Black's \"Wyrm\" \\ ♟\n\t"
    run = Run.new(input, 9123)
    run.finish_room(walk_to_boss(run).last, true, 12.75)
    run.next_floor!
    run.route.toggle('c5l1')
    room = run.enter(run.route.steps.first)
    run.miss(room[:puzzles].first)
    run.take_relic('phoenix')
    4.times { |i| run.wrong_move!(i) }
    assert_equal :phoenix, run.wrong_move!(4)
    run.use_hint!
    saved = JSON.parse(RunSave.json(run.save_data))
    copy = Run.resume(input, saved)
    assert_equal run.save_data, copy.save_data
    assert_equal run.route.steps, copy.route.steps
    assert_equal walk_to_boss(run), walk_to_boss(copy)
    assert_equal run.relic_offer(3), copy.relic_offer(3)
    assert_equal :hurt, copy.wrong_move!(5)
    assert_equal :dead, copy.wrong_move!(6)
  end

  def test_bosses_weakest_first_with_a_guardian_and_their_own_puzzles
    run = Run.new(data, 7)
    names = run.floors.map { |f| f[:boss][:name] }
    assert_match(/Elder/, names[0])
    assert_equal ['The French Wyrm', 'The Kings Gambit Lich'], names[1, 2]
    lich = run.floors[2][:boss][:puzzles]
    assert_equal 3, lich.length
    assert lich.all? { |p| p['openingFamily'] == 'Kings Gambit' }
    assert_equal 3, lich.last['solution'].length, 'the last phase is the longest line'
    ids = run.floors.flat_map { |f| f[:boss][:puzzles].map { |p| p['id'] } }
    assert_equal ids.uniq.length, ids.length, 'no puzzle in two bosses'
  end

  def test_no_puzzle_twice_in_a_run
    run = Run.new(data, 3)
    seen = []
    run.floors.each { |f| seen.concat(f[:boss][:puzzles].map { |p| p['id'] }) }
    Run::FLOORS.times do
      walk_to_boss(run).each do |room|
        next if room[:type] == :boss || room[:puzzles].nil?
        seen.concat(room[:puzzles].map { |p| p['id'] })
      end
      run.finish_room({ type: :boss, puzzles: [] }, true, 10)
      run.next_floor!
    end
    assert_equal seen.uniq.length, seen.length
    assert run.won?
  end

  def test_hearts_potions_and_relics
    run = Run.new(data, 5)
    assert_equal :undo, run.wrong_move!(0)
    assert_equal 0, run.items['undo']
    assert_equal :hurt, run.wrong_move!(1)
    assert_equal 3, run.hp
    run.take_relic('second_wind')
    assert_equal :free, run.wrong_move!(0)
    assert_equal :hurt, run.wrong_move!(1)
    run.take_relic('phoenix')
    assert_equal :hurt, run.wrong_move!(1)
    assert_equal :phoenix, run.wrong_move!(1)
    assert_equal 2, run.hp
    assert_equal :hurt, run.wrong_move!(1)
    assert_equal :dead, run.wrong_move!(1)
    assert run.lost?
  end

  def test_gold_heal_and_relic_offers
    run = Run.new(data, 9)
    p = data['puzzles'][0]
    gains = run.finish_room({ type: :ghost, puzzles: [p] }, true, 12)
    assert_equal 25, gains[:gold]
    assert_empty gains[:relics]
    run.take_relic('gold_tooth')
    assert_equal 30, run.finish_room({ type: :ghost, puzzles: [p] }, false, 40)[:gold]
    elite = run.finish_room({ type: :elite, puzzles: [p] }, false, 40)
    assert_equal 3, elite[:relics].length
    refute_includes elite[:relics], 'gold_tooth'
    run.wrong_move!(0)
    run.wrong_move!(1)
    assert_equal 1, run.finish_room({ type: :shrine, puzzles: [p] }, true, 5)[:heal]
    assert_equal 12, run.stats[:best][:seconds]
  end

  def test_shop
    run = Run.new(data, 11)
    stock = run.floor[:stock]
    assert_equal :poor, run.buy(stock, 0)
    run.finish_room({ type: :boss, puzzles: [] }, true, 1) # +75 gold
    assert_equal :full, run.buy(stock, 2)
    assert_equal :ok, run.buy(stock, 0)
    assert_equal 3, run.items['hint']
    assert_equal 50, run.gold
  end

  def test_echo_rooms_use_the_floor_s_lichess_puzzles
    d = data
    d['echoes'] = (0...3).flat_map do |f|
      %w[forkSpider pinSerpent].flat_map { |m| (0...4).map { |i| { 'id' => "e#{f}#{m}#{i}", 'monster' => m, 'floor' => f, 'source' => 'lichess', 'solution' => %w[a] } } }
    end
    run = Run.new(d, 13)
    room = run.build_room(:echo)
    p = room[:puzzles].first
    assert_equal 'lichess', p['source']
    assert_equal 0, p['floor']
    assert_equal 'lichess', Run.new(data.merge('echoes' => d['echoes']), 1).build_room(:echo)[:puzzles].first['source']
    # Without the set, an echo is one of your own puzzles.
    refute Run.new(data, 13).build_room(:echo)[:puzzles].first['source']
  end

  def assert_connected(run, path)
    current = run.node
    path.each do |step|
      assert_includes run.floor[:edges], [current, step]
      current = step
    end
  end

  def test_previews_do_not_roll_puzzles_and_pins_survive_detours
    15.times do |seed|
      run = Run.new(data, seed + 1)
      control = Run.new(data, seed + 1)
      route = run.route
      route.toggle('c5l1')
      assert_equal 5, route.steps.length
      route.toggle(route.steps[2])
      assert_equal 2, route.pins.length
      until run.available.empty?
        before = route.steps
        run.floor[:nodes].each_key do |id|
          preview = route.preview(id)
          if route.reachable?(id)
            assert_includes preview, id
            assert_connected(run, preview)
          else
            assert_empty preview
          end
        end
        assert_equal before, route.steps
        choice = run.available.last
        assert_equal control.enter(choice), run.enter(choice)
        assert_connected(run, route.steps)
        assert_empty route.pins - route.steps
      end
      assert_empty route.steps
    end
  end

  def test_pinning_and_unpinning_a_new_branch
    run = Run.new(data, 8)
    a, b = run.available
    refute run.route.toggle('unknown')
    refute run.route.toggle(run.node)
    assert run.route.toggle(a)
    assert_equal [a], run.route.steps
    assert run.route.toggle(b)
    assert_equal [b], run.route.pins
    assert run.route.toggle(b)
    assert_empty run.route.steps
    run.route.toggle('c5l1')
    run.finish_room(run.build_room(:boss), true, 5)
    run.next_floor!
    assert_empty run.route.steps
    assert_empty run.route.pins
  end

  def test_three_clean_phases_earn_one_scroll_and_wrong_move_resets_streak
    run = Run.new(data, 8)
    boss = run.build_room(:boss)
    run.finish_room(boss, true, 12)
    assert_equal 3, run.items['hint']
    assert_equal 3, run.stats[:streak]
    run.next_floor!
    run.wrong_move!(0)
    refute run.record_solve(data['puzzles'].first, :ghost, false, 10)
    assert_equal 0, run.stats[:streak]
    assert_equal 3, run.stats[:first_try]
    assert_equal 4, run.stats[:puzzles]
    assert_equal 3, run.items['hint']
  end

  def test_shop_trades_surplus_hints_and_refreshes_owned_relics
    run = Run.new(data, 9)
    old = run.floor[:stock]
    id = old[3][:relic]
    run.take_relic(id)
    assert_equal :sold, run.buy(old, 3)
    stock = run.build_room(:shop)[:stock]
    refute_includes stock.map { |item| item[:relic] }, id
    index = stock.index { |item| item[:id] == 'trade' }
    2.times { assert_equal :ok, run.buy(stock, index) }
    assert_equal :empty, run.buy(stock, index)
    assert_equal 30, run.gold
    assert_equal 0, run.items['hint']
    assert_equal :ok, run.buy(stock, 0)
    assert_equal 5, run.gold
  end
end
