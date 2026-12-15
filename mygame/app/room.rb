# A puzzle room in the dungeon: a ghost, echo, elite, shrine or boss. One or
# more of your mined puzzles on the board (a boss has three phases), the
# monster they feed, and what each move costs. Hearts, gold and items belong
# to the run; the room reports back to the game when it is over.

class PuzzleRoom
  REPLY_DELAY = 36
  FLASH = 40
  PHASE_DELAY = 70
  DEATH_DELAY = 120
  LANTERN_SECONDS = 30
  MONSTER_SPRITES = {
    'forkSpider' => 'spider', 'loosePieceGoblin' => 'goblin', 'pinSerpent' => 'serpent', 'panicImp' => 'imp'
  }

  attr_reader :session, :message

  def initialize(game, room)
    @game = game
    @run = game.run
    @room = room
    @puzzles = room[:puzzles]
    @board = BoardView.new(48, 116, 64)
    @tick = 0
    @wrong_in_room = 0
    @phase = 0
    @done_at = nil
    @dead_at = nil
    @next_phase_at = nil
    @gains = nil
    @monster_hit = 0
    @monster_gone = 0
    open_phase
    Sfx.play('step', 0.5)
  end

  # Where effects come from: the monster's portrait, the hearts, the gold.
  STAGE = [612, 116]
  PORTRAIT = [STAGE[0] + 84, STAGE[1] + 84]
  GOLD_AT = Hud.gold_center

  def heart_at(i)
    Hud.heart_center(i)
  end

  # Floating words over the board: NICE!, HINT, POTION.
  def pop(word, color, size = 56)
    Fx.text(word, @board.x + 256, @board.y + 200, color, size)
  end

  def boss?
    @room[:type] == :boss
  end

  def shrine?
    @room[:type] == :shrine
  end

  def puzzle
    @puzzles[@phase]
  end

  def open_phase
    @session = PuzzleSession.new(puzzle)
    @board.flipped = @session.player_color == 'b'
    @selected = nil
    @drag = nil
    @bad = nil
    @reply_at = nil
    @wrong_here = 0
    @started = @tick
    @lantern_lit = false
    @monster_gone = 0
    if boss?
      say(boss_taunt)
    elsif shrine?
      say('Rest here. Mistakes are free.')
    else
      say(opening_line)
    end
  end

  # What the monster says, in a few words.
  def say(text, color = :text)
    @message = text
    @message_color = color
  end

  def opening_line
    return 'Same trick. New board.' if echo?
    played_san ? "Remember #{played_san}? I do." : 'Remember me?'
  end

  def boss_taunt
    return 'You lost this one. Again?' unless played_san
    ["Remember #{played_san}?", "#{played_san} again? Go on.", 'Last phase. Long line.'][[@phase, 2].min]
  end

  def played_san
    puzzle['played'] && puzzle['played']['san']
  end

  def seconds
    (@tick - @started) / 60.0
  end

  # ---- input ----

  def tick(args)
    @tick += 1
    kb = args.inputs.keyboard
    mouse = args.inputs.mouse
    if @dead_at && @tick >= @dead_at
      @game.run_over(@room, puzzle: puzzle, played: @last_san)
      return
    end
    if @next_phase_at && @tick >= @next_phase_at
      @next_phase_at = nil
      @phase += 1
      open_phase
    end
    if @reply_at && @tick >= @reply_at
      @reply_at = nil
      before = @session.position
      move = @session.play_reply!
      if move
        say("#{@last_reply_san}. Your move.")
        moved(before, move, true)
      end
    end
    lantern
    Fx.embers(boss? ? 0.35 : (shrine? ? 0.04 : 0.08))
    @monster_hit -= 1 if @monster_hit > 0
    @monster_gone += 1 if @gains && @monster_gone < 60
    @bad = nil if @bad_until && @tick > @bad_until
    if @gains
      leave if kb.key_down.enter || kb.key_down.space || UI.clicked?(mouse, continue_rect)
    else
      use_hint if kb.key_down.h || UI.clicked?(mouse, hint_rect)
      handle_mouse(mouse) unless @dead_at || @next_phase_at
    end
    render(Fx.out, mouse)
  end

  def lantern
    return unless @run.relic?('lantern') && !@lantern_lit && @session.status == :player && @session.hints.zero?
    return if seconds < LANTERN_SECONDS
    @lantern_lit = true
    @session.hint!
    Sfx.play('hint', 0.5)
    sparkle_hint
    pop('LANTERN', :gold, 44)
  end

  def hint_ok?
    @session.status == :player && @session.hints < 2 && @run.items['hint'] > 0 && !@dead_at
  end

  def use_hint
    return unless hint_ok? && @run.use_hint!
    @session.hint!
    @session.hint! if @run.relic?('oracle_eye')
    Sfx.play('hint', 0.6)
    sparkle_hint
    pop('HINT', :good, 48)
  end

  def leave
    @game.room_done(@room, @gains, seconds: @room_seconds, first_try: @wrong_in_room.zero?, puzzle: puzzle)
  end

  def handle_mouse(mouse)
    return if @session.status != :player
    if mouse.click
      sq = @board.square_at(mouse.click)
      if sq && @selected && sq != @selected && !own_piece?(sq)
        attempt(@selected, sq, true)
        @selected = nil
      elsif sq && own_piece?(sq)
        Sfx.play('pick', 0.5) unless @selected == sq
        @selected = sq
        @drag = { from: sq, x: mouse.click.x, y: UI::H - mouse.click.y, x0: mouse.click.x, y0: mouse.click.y, moved: false }
      else
        @selected = nil
      end
    end
    if @drag && mouse.button_left
      @drag[:x] = mouse.x
      @drag[:y] = UI::H - mouse.y
      @drag[:moved] = true if (mouse.x - @drag[:x0]).abs + (mouse.y - @drag[:y0]).abs > 6
    end
    if @drag && mouse.up
      to = @board.square_at(mouse.up)
      from = @drag[:from]
      @drag = nil
      if to && to != from
        attempt(from, to)
        @selected = nil
      end
    end
  end

  def own_piece?(sq)
    piece = @session.position[sq]
    piece && @session.position.own?(piece, @session.player_color)
  end

  def attempt(from, to, slide = false)
    pos = @session.position
    candidates = pos.legal_moves_from(from).select { |m| m.to == to }
    return if candidates.empty?
    move = candidates.find { |m| m.promo.nil? || m.promo == @session.promotion_for(from, to) } || candidates.first
    san = pos.san(move)
    @last_san = san
    result = @session.try(move)
    moved(pos, move, slide) unless result == :wrong
    case result
    when :wrong then wrong(san, to)
    when :correct
      Sfx.play('correct', 0.55)
      hit_monster(4)
      reply_move = @session.position.move_from_uci(@session.expected)
      @last_reply_san = reply_move ? @session.position.san(reply_move) : @session.expected
      @reply_at = @tick + REPLY_DELAY
      pop('NICE!', :good)
      say('Hmph. Lucky.')
    when :solved then solved(san)
    end
  end

  def wrong(san, to)
    @bad = to
    @bad_until = @tick + FLASH
    bx, by = @board.center(to)
    if shrine?
      Sfx.play('deny', 0.4)
      Fx.burst(bx, by, :dim, 8, speed: 2, life: 20, size: 5, gravity: 0)
      say('Look again. No harm done.')
      return
    end
    @run.miss(puzzle) if @wrong_here.zero?
    blow = @run.wrong_move!(@wrong_in_room)
    @wrong_here += 1
    @wrong_in_room += 1
    Fx.burst(bx, by, :danger, 14, speed: 4, life: 26, size: 6)
    case blow
    when :free
      Sfx.play('shield', 0.6)
      Fx.rise(bx, by, :light, 14, 50)
      pop('SECOND WIND', :light, 44)
      say("#{san}? Missed me.")
    when :undo
      Sfx.play('potion', 0.6)
      Fx.rise(bx, by, '#ff8a7a', 16, 50)
      pop('POTION', '#ff8a7a', 48)
      say("#{san}? Lucky potion.")
    when :hurt
      lose_heart
      say("#{san}? Ha!", :accent)
    when :phoenix
      lose_heart
      Sfx.play('phoenix', 0.7)
      Fx.flash('#ff8a3a', 120, 30)
      Fx.burst(heart_at(0)[0] + 30, 70, '#ff8a3a', 40, speed: 7, life: 50, glow: true, gravity: -0.05)
      pop('REBORN', '#ff8a3a')
      say('You... rose again?')
    when :dead
      lose_heart
      Sfx.play('death', 0.8)
      Fx.flash(:danger, 140, 50)
      Fx.shake(10, 40)
      say("Gotcha. It was #{@session.solution_san.first}.", :accent)
      @dead_at = @tick + DEATH_DELAY
    end
  end

  def solved(san)
    if boss? && @phase < @puzzles.length - 1
      pop('PHASE BROKEN', :gold, 48)
      say('Argh! Not yet...', :accent)
      @next_phase_at = @tick + PHASE_DELAY
      Sfx.play('boss_hit', 0.8)
      Fx.shake(9, 22)
      Fx.flash(:light, 90, 12)
      hit_monster(30)
      Fx.burst(*PORTRAIT, :danger, 40, speed: 8, life: 45, size: 7, glow: true)
      Fx.burst(*PORTRAIT, :gold, 20, speed: 6, life: 40, size: 5, glow: true)
      return
    end
    @room_seconds = seconds
    @gains = @run.finish_room(@room, @wrong_in_room.zero?, @room_seconds)
    word = boss? ? 'DEFEATED' : (shrine? ? 'HEALED' : 'BANISHED')
    celebrate
    say(shrine? ? 'Rested. Go on.' : 'Nooo...!', :accent)
    pop("#{word}!", shrine? ? :good : :gold, 60)
  end

  # ---- effects ----

  # A move lands: a slide (when it was clicked or is the reply), a knock or
  # a crunch, and dust where it lands.
  def moved(before, move, slide)
    capture = before[move.to] || move.flag == :ep
    @board.animate(move.from, move.to, before[move.from]) if slide
    Sfx.play(capture ? 'capture' : 'place', 0.7, slide && before[move.from] && before.turn != @session.player_color ? 0.85 : 1.0)
    x, y = @board.center(move.to)
    if capture
      Fx.burst(x, y, :paper_edge, 18, speed: 5, life: 30, size: 6)
      Fx.shake(3, 6)
    else
      Fx.burst(x, y + 20, :sq_light, 6, speed: 2, life: 18, size: 4, angle: -Math::PI / 2, spread: 2.4, gravity: 0.1)
    end
  end

  def hit_monster(ticks)
    @monster_hit = [@monster_hit, ticks + 10].max
  end

  def lose_heart
    Sfx.play('wrong', 0.75)
    Fx.shake(7, 16)
    Fx.hurt(45)
    x, y = heart_at(@run.hp)
    Fx.burst(x, y, :danger, 20, speed: 5, life: 40, size: 6)
    Fx.text('-1', x, y + 20, :danger, 40)
  end

  def sparkle_hint
    @session.hint_squares.each do |sq|
      x, y = @board.center(sq)
      Fx.rise(x, y + 20, :gold, 12, 50)
    end
  end

  def celebrate
    if boss?
      Sfx.play('boss_die', 0.9)
      Fx.shake(14, 50)
      Fx.flash(:light, 200, 40)
      Fx.burst(*PORTRAIT, :danger, 80, speed: 12, life: 70, size: 8, glow: true)
      Fx.burst(*PORTRAIT, :gold, 60, speed: 9, life: 80, size: 6, glow: true)
    elsif shrine?
      Sfx.play('heal', 0.7)
      Fx.rise(*PORTRAIT, :good, 30, 120)
    else
      Sfx.play('banish', 0.8)
      Fx.flash(:light, 110, 18)
      Fx.rise(*PORTRAIT, '#cfe7e3', 40, 120, size: 7)
      Fx.burst(*PORTRAIT, :gold, 30, speed: 7, life: 45, size: 5, glow: true)
    end
    if @gains && @gains[:gold] > 0
      Fx.coins(PORTRAIT[0], PORTRAIT[1], GOLD_AT[0], GOLD_AT[1], [(@gains[:gold] / 5).to_i, 20].min)
      Fx.text("+#{@gains[:gold]}", GOLD_AT[0], GOLD_AT[1] + 40, :gold, 44)
      Sfx.play('coin', 0.5)
    end
    if @gains && @gains[:heal] > 0
      Fx.text("+#{@gains[:heal]}", heart_at(@run.hp - 1)[0], 110, :good, 40)
    end
  end

  # ---- drawing ----

  def hint_rect
    [STAGE[0], 616, 300, 64]
  end

  def continue_rect
    [STAGE[0] + 316, 616, 328, 64]
  end

  def render(out, mouse)
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    Hud.render(out, @run, boss? ? @room[:boss][:name] : room_title)
    marks = {
      last: @session.last_move, hint: @session.hint_squares, bad: @bad, selected: @selected,
      dests: @selected ? @session.position.legal_moves_from(@selected).map(&:to) : [],
      drag: @drag && @drag[:moved] ? @drag : nil
    }
    @board.render(out, @session.position, marks)
    render_stage(out)
    render_task(out)
    render_buttons(out, mouse)
    if @dead_at
      k = 1.0 - (@dead_at - @tick) / DEATH_DELAY.to_f
      out << UI.rect(0, 0, UI::W, UI::H, '#2a0000', (k * 200).to_i)
    end
  end

  # A Lichess puzzle with the trick you just met, not one of your own games.
  def echo?
    puzzle && puzzle['source'] == 'lichess'
  end

  def room_title
    return 'The Shrine' if shrine?
    name = MONSTER_NAMES[puzzle['monster']] || 'Ghost'
    return "Echo of the #{name}" if echo?
    @room[:type] == :elite ? "Elite #{name}" : name
  end

  def task_text
    case puzzle['kind']
    when 'mate' then "Mate in #{puzzle['mateIn']}"
    when 'defense' then 'Spot the danger'
    else 'Find the best move'
    end
  end

  KIND = { ghost: ['GHOST', :danger], echo: ['ECHO', :dim], elite: ['ELITE', :danger],
           shrine: ['SHRINE', :good], boss: ['BOSS', :danger] }

  # The monster, its kind and what it says.
  def render_stage(out)
    x, y = STAGE
    out << UI.rect(x, y, 168, 168, :edge)
    out << UI.rect(x + 4, y + 4, 160, 160, :ink)
    path = if boss?
             b = @room[:boss]
             b[:guardian] ? "sprites/monsters/#{MONSTER_SPRITES[b[:monster]] || 'ghost'}.png" : 'sprites/monsters/lich.png'
           elsif shrine? then 'sprites/items/flower.png'
           else "sprites/monsters/#{MONSTER_SPRITES[puzzle['monster']] || 'ghost'}.png"
           end
    portrait(out, path)
    label, color = KIND[@room[:type]] || KIND[:ghost]
    UI.text(out, x + 196, y + 2, label, 26, color)
    if boss?
      @puzzles.each_with_index do |_, i|
        c = i < @phase || (i == @phase && @gains) ? :good : (i == @phase ? :gold : :locked)
        out << UI.rect(x + 280 + i * 30, y + 8, 22, 22, :ink)
        out << UI.rect(x + 283 + i * 30, y + 11, 16, 16, c)
      end
    end
    UI.bubble(out, x + 196, y + 46, 448, @message.to_s, 30, @message_color)
  end

  # The task in big letters, your colour, the moves to find and the clock.
  def render_task(out)
    x = STAGE[0]
    UI.text(out, x, 318, task_text, 60, :gold, font: UI::TITLE_FONT)
    color = @session.player_color
    out << UI.rect(x, 390, 52, 52, color == 'w' ? :sq_dark : :sq_light)
    UI.sprite(out, x + 2, 392, 48, 48, "sprites/pieces/#{color}k.png")
    UI.text(out, x + 64, 398, color == 'w' ? 'You play White' : 'You play Black', 30, :light)
    total = @session.player_moves_total
    total.times do |i|
      done = i < @session.player_moves_done
      out << UI.rect(x + i * 40, 462, 32, 32, done ? :good : (i == @session.player_moves_done ? :gold : :edge))
      out << UI.rect(x + i * 40 + 4, 466, 24, 24, done ? :good : :ink)
    end
    UI.text(out, x + total * 40 + 8, 462, total == 1 ? '1 move' : "#{total} moves", 28, :dim)
    UI.text(out, 1256, 458, UI.clock(@gains ? @room_seconds : seconds), 40, :dim, anchor_x: 1, font: UI::NUM_FONT)
    if @run.stats[:rooms] <= 1 && !@gains && @session.player_moves_done.zero?
      UI.text(out, x, 548, 'Drag a piece, or click it and then a square.', 26, :dim)
    end
  end

  # The monster breathes, flinches red when hit, and fades away when beaten.
  def portrait(out, path)
    x, y = STAGE
    bob = (Math.sin(@tick / 14.0) * 3).round
    hx = @monster_hit > 0 ? ((rand - 0.5) * @monster_hit * 0.6).round : 0
    a = 255 - (@monster_gone * 255 / 60)
    a = 0 if a < 0
    UI.sprite(out, x + 8 + hx, y + 8 + bob, 152, 152, path, a: a)
    if @monster_hit > 0
      UI.sprite(out, x + 8 + hx, y + 8 + bob, 152, 152, path, r: 255, g: 60, b: 40, a: [@monster_hit * 12, 200].min, blendmode_enum: 2)
    end
  end

  def render_buttons(out, mouse)
    UI.button(out, *hint_rect, 'H', "Hint  x#{@run.items['hint']}", hint_ok? && !@gains, UI.hover?(mouse, hint_rect) && hint_ok?)
    return unless @gains
    UI.button(out, *continue_rect, 'Ent', boss? ? 'Claim reward' : 'Continue', true, true)
  end
end

# Hooks for Snapshot (app/dev/snapshot.rb) to stage a screen.
class PuzzleRoom
  def finished?
    !@gains.nil?
  end

  def dying?
    !@dead_at.nil?
  end

  def debug_select
    uci = @session.expected
    @selected = Position.parse_square(uci[0, 2]) if uci
  end

  def debug_solve
    guard = 0
    until @gains || guard > 40
      guard += 1
      if @next_phase_at
        @next_phase_at = nil
        @phase += 1
        open_phase
      elsif @session.status == :opponent
        @session.play_reply!
      else
        uci = @session.expected
        attempt(Position.parse_square(uci[0, 2]), Position.parse_square(uci[2, 2]))
      end
    end
  end

  def debug_wrong
    @session.position.legal_moves.each do |m|
      next if m.uci == @session.expected
      attempt(m.from, m.to)
      return
    end
  end
end
