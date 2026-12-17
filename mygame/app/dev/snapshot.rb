# Screenshots on request, for checking the look without touching the window.
# Write a request into mygame/data/shot.txt while the game runs; the game
# stages it (on a fixed seed), saves mygame/data/shot.png a few frames
# later and clears the request.
#   title | guide              title screen or field guide
#   map [n] [plan]             floor 1 after n rooms, optionally pin the boss
#   room TYPE [select|solve|wrong|plan|variation]
#                              a ghost, echo, elite, shrine or boss room
#   shop                       the Pawnbroker
#   result [TYPE]              after a room (elite and boss offer relics)
#   over                       the run-over screen
#   won                        the dungeon cleared
#   auto [die]                 plays a whole run through the real screens
#                              (solving every room, or failing the first
#                              puzzle with die) and shoots the end screen
module Snapshot
  WAIT = 14
  SEED = 1234

  def self.update(args)
    st = args.state
    if st.shot_at && Kernel.tick_count >= st.shot_at
      args.outputs.screenshots << { x: 0, y: 0, w: 1280, h: 720, path: 'data/shot.png', r: 0, g: 0, b: 0, a: 0 }
      st.shot_at = false
      $gtk.write_file('data/shot.txt', '')
      return
    end
    if st.auto
      drive(st, st.game)
      return
    end
    return if st.shot_at || Kernel.tick_count % 30 != 0
    req = $gtk.read_file('data/shot.txt')
    return unless req && !req.strip.empty?
    stage(st.game, req.strip.split(' '))
    st.shot_at = Kernel.tick_count + WAIT unless st.auto
  end

  # One step of autoplay every few frames, through the same screens a player uses.
  def self.drive(st, game)
    return unless Kernel.tick_count % 4 == 0
    auto = st.auto
    auto[:steps] += 1
    screen = game.screen
    run = game.run
    case screen
    when MapScreen
      id = run.available.first
      game.enter_room(run.enter(id))
    when PuzzleRoom
      if screen.finished?
        screen.leave
      elsif auto[:die] && !screen.dying?
        screen.debug_wrong
      elsif !auto[:die]
        screen.debug_solve
      end
    when ShopScreen
      screen.buy(0)
      game.back_to_map
    when ResultScreen
      screen.debug_finish
    when RunEndScreen
      puts "AUTO: run ended after #{auto[:steps]} steps; won=#{run.won?} rooms=#{run.stats[:rooms]} floors=#{run.stats[:floors]} gold=#{run.gold} hp=#{run.hp} relics=#{run.relics.inspect}"
      st.auto = false
      st.shot_at = Kernel.tick_count + WAIT
    end
    if auto[:steps] > 2000
      puts 'AUTO: gave up after 2000 steps'
      st.auto = false
    end
  end

  def self.stage(game, words)
    kind = words[0]
    if kind == 'auto'
      $gtk.args.state.auto = { die: words[1] == 'die', steps: 0 }
      game.new_run(SEED)
      return
    end
    if kind == 'title' || kind == 'guide'
      game.goto(TitleScreen.new(game))
      game.toggle_guide if kind == 'guide'
      return
    end
    game.new_run(SEED)
    run = game.run
    case kind
    when 'map'
      (words[1] || '0').to_i.times do
        id = run.available.find { |i| run.node_info(i)[:type] != :boss }
        break unless id
        room = run.enter(id)
        run.finish_room(room, true, 20) if room[:puzzles]
      end
      run.route.toggle('c5l1') if words[2] == 'plan'
      game.goto(MapScreen.new(game))
    when 'room'
      room = run.build_room((words[1] || 'ghost').to_sym)
      screen = PuzzleRoom.new(game, room)
      game.goto(screen)
      case words[2]
      when 'select' then screen.debug_select
      when 'solve' then screen.debug_solve
      when 'wrong' then screen.debug_wrong
      when 'plan' then screen.debug_plan
      when 'variation' then screen.debug_variation
      end
    when 'shop'
      game.goto(ShopScreen.new(game, run.build_room(:shop)))
    when 'result'
      room = run.build_room((words[1] || 'ghost').to_sym)
      gains = run.finish_room(room, true, 14)
      game.goto(ResultScreen.new(game, room, gains, seconds: 14, first_try: true, puzzle: room[:puzzles].last))
    when 'over'
      room = run.build_room(:ghost)
      3.times { run.finish_room(run.build_room(:ghost), true, 30) }
      game.goto(RunEndScreen.new(game, room, puzzle: room[:puzzles].first, played: 'Qd2'))
    when 'won'
      Run::FLOORS.times do
        run.finish_room(run.build_room(:boss), true, 40)
        run.next_floor! unless run.won?
      end
      game.goto(RunEndScreen.new(game, nil, {}))
    end
  end
end
