# A puzzle room in the dungeon: a ghost, echo, elite, shrine or boss. One or
# more of your mined puzzles on the board (a boss has three phases), the
# monster they feed, and what each move costs. Hearts, gold and items belong
# to the run; the room reports back to the game when it is over.

class PuzzleRoom
  REPLY_DELAY = 30
  FLASH = 40
  PHASE_DELAY = 70
  DEATH_DELAY = 120
  LANTERN_SECONDS = 30

  attr_reader :session, :message

  def initialize(game, room, saved = nil)
    @game = game
    @run = game.run
    @room = room
    @puzzles = room[:puzzles]
    @board = BoardView.new(48, 116)
    @tick = 0
    @wrong_in_room = 0
    @phase = saved ? saved['phase'] : 0
    @controls = LineControls.new(630, 492, 594)
    @evaluation = Evaluation.new(game.engine, @board)
    @scrolls = 0
    @elapsed = 0
    @dead_at = nil
    @next_phase_at = nil
    @gains = nil
    @monster_hit = 0
    @monster_gone = 0
    open_phase
    saved ? restore(saved) : Sfx.play('step', 0.5)
  end

  def save_data
    { kind: 'room', type: @room[:type], puzzles: boss? ? nil : @puzzles, phase: @phase,
      tick: @tick, started: @started, elapsed: @elapsed, scrolls: @scrolls,
      wrong_in_room: @wrong_in_room, wrong_here: @wrong_here, lantern: @lantern_lit,
      hints: @session.hints, mistakes: @session.mistakes, message: @message, color: @message_color,
      san: @last_san, reply_san: @last_reply_san, reply_at: @reply_at, dead_at: @dead_at,
      next_phase_at: @next_phase_at, gains: @gains, line: @line.save_data,
      review: @review && @review.save_data, input: @input.save_data,
      analysis: @analysis && @analysis.save_data, live_input: @live_input && @live_input.save_data }
  end

  def restore(saved)
    @tick, @started, @elapsed = saved['tick'], saved['started'], saved['elapsed']
    @scrolls, @lantern_lit = saved['scrolls'], saved['lantern']
    @wrong_in_room, @wrong_here = saved['wrong_in_room'], saved['wrong_here']
    @last_san, @last_reply_san = saved['san'], saved['reply_san']
    @reply_at, @dead_at, @next_phase_at = saved['reply_at'], saved['dead_at'], saved['next_phase_at']
    say(saved['message'], saved['color'].to_sym)
    raise 'Incorrect puzzle' unless saved['line']['fen'] == @session.position.fen
    @line = BoardLine.resume(saved['line'])
    @session.restore(@line.moves, saved['hints'], saved['mistakes'])
    @review = MoveReview.resume(saved['review']) if saved['review']
    @input.restore(saved['input'])
    if saved['analysis']
      @analysis = BoardLine.resume(saved['analysis'])
      @live_input = BoardInput.new(@board)
      @live_input.restore(saved['live_input'])
    end
    if saved['gains']
      @gains = RunSave.fields(saved['gains'])
      @room_seconds = @elapsed
      @monster_gone = 60
    end
    raise 'Invalid puzzle progress' if @session.solved? != !!(@gains || @next_phase_at)
    raise 'Missing reply' if (@session.status == :opponent) != !!@reply_at
  end

  # Where effects come from: the monster's portrait, the hearts, the gold.
  STAGE = [612, 116]
  PORTRAIT = [STAGE[0] + 84, STAGE[1] + 84]

  def heart_at(i)
    Hud.heart_center(i)
  end

  # Float the status by the monster so it doesn't obscure a piece.
  def pop(word, color, size = 56)
    Fx.text(word, PORTRAIT[0], PORTRAIT[1] + 24, color, size)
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
    @input = BoardInput.new(@board)
    @board.stop
    @line = BoardLine.new(@session.position, @session.last_move)
    @review = nil
    @analysis = nil
    @last_san = nil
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
    return 'Can you see the same trick?' if echo?
    played_san ? "Remember #{played_san}? I do." : 'Remember me?'
  end

  def boss_taunt
    return ['First, get past me.', 'You have my attention.', 'One last test.'][@phase] unless played_san
    ["Remember #{played_san}?", "#{played_san} again? Go on.", 'Last phase. Long line.'][[@phase, 2].min]
  end

  def played_san
    puzzle['played'] && puzzle['played']['san']
  end

  def seconds
    (@tick - @started) / 60.0
  end

  def cancel_gesture
    @input.cancel unless @input.promotion
  end

  def displayed_line
    @analysis || @line
  end

  # ---- input ----

  def tick(args)
    @tick += 1
    kb = args.inputs.keyboard
    mouse = args.inputs.mouse
    if @dead_at && @tick >= @dead_at
      @game.run_over(@room, puzzle: puzzle, played: @last_san, position: @session.position,
                     remaining: @session.remaining, last_move: @session.last_move, review: @review)
      return
    end
    if @next_phase_at && @tick >= @next_phase_at
      @next_phase_at = nil
      @phase += 1
      open_phase
    end
    if @reply_at && @tick >= @reply_at && @evaluation.hold_capture?(@session.expected, @tick - @reply_at)
      @started += 1 # Exclude the extra display time from the puzzle clock.
    elsif @reply_at && @tick >= @reply_at
      @reply_at = nil
      before = @session.position
      move = @session.play_reply!
      if move
        say("#{@last_reply_san}. Your move.")
        @line.play(move, @last_reply_san)
        moved(before, move, true)
      end
    end
    lantern unless @analysis || @dead_at
    Fx.embers(boss? ? 0.35 : (shrine? ? 0.04 : 0.08))
    @monster_hit -= 1 if @monster_hit > 0
    @monster_gone += 1 if @gains && @monster_gone < 60
    @bad = nil if @bad_until && @tick > @bad_until
    unless @dead_at || @evaluation.toggle?(mouse, kb.key_down) || @next_phase_at || @reply_at
      controls(mouse, kb)
    end
    render(Fx.out, mouse)
  end

  def controls(mouse, kb)
    keys = kb.key_down
    if @game.engine.available? && (keys.s || UI.clicked?(mouse, UI.footer(PLAY_ON)))
      line = displayed_line
      return if line.ending || @input.promotion
      @input.cancel
      @game.goto(PlayOnScreen.new(@game, line, @session.player_color))
      return
    end
    if @gains && (keys.enter || keys.space || UI.clicked?(mouse, continue_rect))
      leave
      return
    end
    return if @input.toolbar?(mouse, keys)
    if !@gains && (keys.v || UI.clicked?(mouse, @analysis ? continue_rect : variation_rect) ||
                   (@analysis && keys.escape && !@input.promotion && !@input.drawing))
      toggle_analysis
      return
    end
    if @analysis || @gains
      return if @controls.update(mouse, keys, @analysis || @line, @board, @input)
    elsif keys.h || UI.clicked?(mouse, hint_rect)
      use_hint
      return
    end

    pos = @analysis ? @analysis.position : @session.position
    gesture = @input.update(mouse, kb, pos, !@gains && !(@analysis && @analysis.ending))
    return unless gesture
    if @analysis
      from, to, slide, promo = gesture
      move = pos.legal_moves_from(from).find { |m| m.to == to && m.promo == promo }
      @analysis.play(move)
      @board.animate(move, pos, slide)
      Sfx.play(pos[to] || move.flag == :ep ? 'capture' : 'place', 0.5)
    else
      attempt(*gesture)
    end
  end

  def toggle_analysis
    @board.stop
    @input.cancel
    if @analysis
      @analysis = nil
      @input = @live_input
      @live_input = nil
    else
      @live_input = @input
      @analysis = BoardLine.new(@session.position, @session.last_move)
      @input = BoardInput.new(@board)
    end
    Sfx.play('pick', 0.5)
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
    if @gains[:relics].empty?
      Sfx.play(@run.state == :cleared ? 'descend' : 'step', 0.6)
      @game.back_to_map
    else
      @game.room_done(@room, @gains, seconds: @room_seconds, first_try: @wrong_in_room.zero?,
                     puzzle: puzzle, best: @line.notation.first)
    end
  end

  def attempt(from, to, slide = false, promo = nil)
    pos = @session.position
    move = @session.move_for(from, to, promo)
    return unless move
    san = pos.san(move)
    @last_san = san
    result = @session.try(move)
    if @game.engine.available?
      @review = MoveReview.new(pos, move, result == :wrong ? nil : @session.position)
    end
    @input.clear
    unless result == :wrong
      @bad = nil
      @line.play(move, san)
      moved(pos, move, slide)
    end
    case result
    when :wrong then wrong(san, to)
    when :correct
      Sfx.play('correct', 0.55, 1.0 + @session.player_moves_done * 0.07)
      hit_monster(4)
      reply_move = @session.position.move_from_uci(@session.expected)
      @last_reply_san = reply_move ? @session.position.san(reply_move) : @session.expected
      @reply_at = @tick + REPLY_DELAY
      Fx.text(san, PORTRAIT[0], STAGE[1] + 24, :good, 42)
      say('Hmph. Lucky.')
    when :solved then solved(san)
    end
  end

  def wrong(san, to)
    @bad = to
    @bad_until = @tick + FLASH
    bx, by = @board.center(to)
    if shrine?
      @wrong_here += 1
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
      say("Potion saved you from #{san}.")
    when :hurt
      lose_heart
      say("#{san} cost you a heart.", :accent)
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
      say("Gotcha. It was #{@session.position.san(@session.position.move_from_uci(@session.expected))}.", :accent)
      @dead_at = @tick + DEATH_DELAY
    end
  end

  def solved(san)
    @elapsed += seconds
    if @run.record_solve(puzzle, @room[:type], @wrong_here.zero?, seconds)
      @scrolls += 1
      Fx.text('+1 HINT', Hud::BAG_X + 14, 112, :teal, 38)
      Sfx.play('hint', 0.5, 1.2)
    end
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
    @room_seconds = @elapsed
    @gains = @run.claim_room(@room, @wrong_in_room.zero?)
    @input = BoardInput.new(@board)
    celebrate
    say(shrine? ? 'The shrine is quiet.' : "#{san} finished it!", :accent)
  end

  # ---- effects ----

  # A move lands: a slide (when it was clicked or is the reply), a knock or
  # a crunch, and dust where it lands.
  def moved(before, move, slide)
    capture = before[move.to] || move.flag == :ep
    @board.animate(move, before, slide)
    Sfx.play(capture ? 'capture' : 'place', 0.7, slide && before[move.from] && before.turn != @session.player_color ? 0.85 : 1.0)
    x, y = @board.center(move.to)
    if capture
      Fx.burst(x, y, :paper_edge, 18, speed: 5, life: 30, size: 6)
      Fx.shake(3, 6)
    else
      Fx.burst(x, y + 20, BoardView.colors.first, 6, speed: 2, life: 18, size: 4, angle: -Math::PI / 2, spread: 2.4, gravity: 0.1)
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
      gx, gy = Hud.gold_center
      Fx.coins(PORTRAIT[0], PORTRAIT[1], gx, gy, [(@gains[:gold] / 5).to_i, 20].min)
      Fx.text("+#{@gains[:gold]}", gx, gy + 40, :gold, 44)
      Sfx.play('coin', 0.5)
    end
    if @gains && @gains[:heal] > 0
      Fx.text("+#{@gains[:heal]}", heart_at(@run.hp - 1)[0], 110, :good, 40)
    end
  end

  # ---- drawing ----

  PLAY_ON = [1044, 622, 208, 70]

  def hint_rect
    [612, 622 + UI.spread, @game.engine.available? ? 198 : 295, 70]
  end

  def variation_rect
    UI.footer(@game.engine.available? ? [822, 622, 210, 70] : [920, 622, 332, 70])
  end

  def continue_rect
    [612, 622 + UI.spread, @game.engine.available? ? 420 : 640, 70]
  end

  def render(out, mouse)
    UI.backdrop(out, 110)
    Hud.render(out, @run, boss? ? @room[:boss][:name] : room_title)
    line = @analysis || @line
    marks = @input.highlights
    marks[:last] = line.last_move
    unless @analysis || @gains
      marks[:hint] = @session.hint_squares
      if marks[:hint].length == 2
        marks[:plan] = [[marks[:hint][0], marks[:hint][1], :good]] + marks[:plan]
      end
      marks[:bad] = @bad
    end
    review = @analysis || @gains ? @evaluation.follow(line) : @review
    @evaluation.render_board(out, line.position, marks, review)
    @input.render_toolbar(out, mouse)
    render_stage(out)
    render_task(out, mouse, line)
    @evaluation.render(out, mouse, line, review)
    render_buttons(out, mouse)
    if @dead_at
      k = 1.0 - (@dead_at - @tick) / DEATH_DELAY.to_f
      out << UI.screen.merge(path: :pixel, r: 42, g: 0, b: 0, a: (k * 200).to_i)
    end
  end

  # A Lichess puzzle with the trick you just met, not one of your own games.
  def echo?
    @room[:type] == :echo
  end

  def room_title
    return 'The Shrine' if shrine?
    name = MONSTER_NAMES[puzzle['monster']] || 'Ghost'
    return "Echo of the #{name}" if echo?
    @room[:type] == :elite ? "Elite #{name}" : name
  end

  def task_text
    case puzzle['kind']
    when 'mate' then puzzle['mateIn'] ? "Mate in #{[puzzle['mateIn'] - @session.player_moves_done, 1].max}" : 'Find checkmate'
    when 'defense' then 'Spot the danger'
    else 'Find the best move'
    end
  end

  KIND = { ghost: ['GHOST', :danger], echo: ['ECHO', :violet], elite: ['ELITE', :gold],
           shrine: ['SHRINE', :good], boss: ['BOSS', :danger] }

  # The monster, its kind and what it says.
  def render_stage(out)
    x, y = STAGE
    label, color = KIND[@room[:type]] || KIND[:ghost]
    UI.panel(out, x, y, 168, 168, :ink, :ink, color)
    UI.glow(out, x + 84, y + 92, 150, color, 110)
    path = if boss? then Bestiary.boss(@room[:boss])
           elsif shrine? then 'sprites/items/flower.png'
           else Bestiary.sprite(puzzle['monster'])
           end
    if @gains && @monster_gone > 24
      path = if !@gains[:relics].empty? then 'sprites/items/lantern.png'
             elsif shrine? then 'sprites/items/heart.png'
             else 'sprites/items/coin.png'
             end
      UI.sprite(out, x + 36, y + 36 + (Math.sin(@tick / 10.0) * 5).round, 96, 96, path)
    else
      portrait(out, path)
    end
    label += "    PHASE #{@phase + 1} / #{@puzzles.length}" if boss?
    UI.text(out, x + 196, y + 4, label, 27, color)
    desc = if @gains then 'CLEARED'
           elsif shrine? then 'FREE RETRIES'
           elsif puzzle['rating'] then "RATED #{puzzle['rating']}"
           elsif puzzle['played'] && !boss? then "YOUR GAME    /    MOVE #{@session.position.fullmove}"
           else "MOVE #{@session.position.fullmove}"
           end
    UI.text(out, 1248, y + 4, desc, 25, :dim, anchor_x: 1)
    UI.bubble(out, x + 196, y + 48, 444, @message.to_s, 30, @message_color)
    # Each hit chips off one segment of the monster's health.
    n = @session.player_moves_total
    w = (440 - (n - 1) * 6) / n.to_f
    n.times do |i|
      bx = x + 198 + i * (w + 6)
      out << UI.rect(bx, 267, w, 12, :ink)
      if i < n - @session.player_moves_done
        out << UI.rect(bx + 2, 269, w - 4, 8, color)
        out << UI.rect(bx + 2, 269, w - 4, 2, :cream, 105)
      end
    end
  end

  def render_task(out, mouse, line)
    color = @analysis ? :teal : (@gains ? :good : :gold)
    UI.panel(out, 610, 306, 642, 290, :panel, :ink, @analysis || @gains ? color : :edge)
    turn = line.position.turn
    out << UI.rect(634, 330, 48, 48, turn == 'w' ? BoardView.colors.last : BoardView.colors.first)
    UI.sprite(out, 634, 330, 48, 48, "sprites/pieces/#{turn}k.png")
    status = if @gains then 'Review your line'
             elsif @next_phase_at then 'Next phase...'
             elsif @reply_at then 'Monster replies...'
             elsif @input.drawing then 'Drawing routes'
             elsif line.position.in_check? then turn == 'w' ? 'White in check' : 'Black in check'
             else turn == 'w' ? 'White to move' : 'Black to move'
             end
    UI.text(out, 696, 335, status, 34, :light)
    elapsed = @next_phase_at || @gains ? @elapsed : @elapsed + seconds
    UI.text(out, 1224, 331, UI.clock(elapsed), 42, :dim, anchor_x: 1, font: UI::NUM_FONT)
    title = if @analysis then 'Try a line'
            elsif @gains then boss? ? 'Boss defeated!' : (shrine? ? 'Restored!' : 'Banished!')
            elsif @next_phase_at then 'Phase broken!'
            else task_text
            end
    UI.fit(out, 632, 382, title, 58, color, 594, font: UI::TITLE_FONT)
    UI.fit(out, 634, 452, detail_text, 27, @gains || @analysis ? color : :dim, 586)
    out << UI.rect(634, 488, 590, 2, :edge)
    if @analysis || @gains
      @controls.render(out, mouse, line, @analysis ? 'Play a move to begin' : 'Starting position')
    else
      UI.fit(out, 634, @game.engine.available? ? 498 : 514, board_tip, 27, :light, 586)
    end
  end

  def board_tip
    return 'Choose a promotion piece or press 1 to 4.' if @input.promotion
    return 'Drag to draw. Click a square to mark it. P to play.' if @input.drawing
    return 'Shift green    Ctrl red    Alt blue    C clear' unless @input.marks.empty?
    return 'Play the highlighted move.' if @session.hints == 2
    return 'Move the highlighted piece.' if @session.hints == 1
    if @session.mistakes > 0 && @session.step.zero?
      return Bestiary::TIPS[puzzle['monster']] || 'Look for checks, captures and threats.'
    end
    return @line.caption if @line.index > 0
    return 'Drag a piece, or click it and its destination.' if @run.stats[:rooms] <= 1
    'Try a line to play both sides without losing hearts.'
  end

  def detail_text
    if @analysis
      return 'Checkmate. Step back to try another move.' if @analysis.ending == :mate
      return 'Stalemate. Step back to try another move.' if @analysis.ending == :stalemate
      return 'Draw. Step back to try another move.' if @analysis.ending
      return 'Play either side. Your hearts and hints are safe.'
    end
    if @gains
      gains = []
      gains << "+#{@gains[:gold]} gold" if @gains[:gold] > 0
      gains << "+#{@gains[:heal]} HP" if @gains[:heal] > 0
      gains << 'Full health' if shrine? && @gains[:heal].zero?
      gains << "+#{@scrolls} hint" if @scrolls > 0
      gains << 'First try' if @wrong_in_room.zero? && @wrong_here.zero?
      gains << "Original move  #{played_san}?" if played_san
      return gains.join('   /   ')
    end
    total = @session.player_moves_total
    step = [@session.player_moves_done + 1, total].min
    prize = shrine? ? 'Heal at the shrine' : "+#{@run.payout(@room[:type], @wrong_in_room.zero?)} gold"
    prize += ' and a relic' if boss? || @room[:type] == :elite
    "Move #{step} of #{total}     /     #{prize}"
  end

  # The monster breathes, flinches red when hit, and fades away when beaten.
  def portrait(out, path)
    x, y = STAGE
    bob = (Math.sin(@tick / 14.0) * 3).round
    hx = @monster_hit > 0 && !Fx.gentle? ? ((rand - 0.5) * @monster_hit * 0.6).round : 0
    a = 255 - (@monster_gone * 255 / 60)
    a = 0 if a < 0
    UI.sprite(out, x + 8 + hx, y + 8 + bob, 152, 152, path, a: a)
    if @monster_hit > 0
      UI.sprite(out, x + 8 + hx, y + 8 + bob, 152, 152, path, r: 255, g: 60, b: 40, a: [@monster_hit * 12, 200].min, blendmode_enum: 2)
    end
  end

  def render_buttons(out, mouse)
    if @game.engine.available?
      ended = (@analysis || @line).ending
      ready = !ended && !@dead_at && !@next_phase_at && !@reply_at && !@input.promotion
      label = ended ? (ended == :mate ? 'Checkmate' : 'Draw') : 'Play on'
      UI.footer_button(out, mouse, PLAY_ON, 'S', label, ready)
    end
    if @gains
      label = @gains[:relics].empty? ? (@run.won? ? 'Claim victory' : 'Continue') : 'Choose a relic'
      UI.button(out, *continue_rect, 'Ent', label, true, true)
    elsif @analysis
      UI.button(out, *continue_rect, 'V', 'Return to puzzle', true, UI.hover?(mouse, continue_rect))
    else
      UI.button(out, *hint_rect, 'H', "Hint  x#{@run.items['hint']}", hint_ok?, UI.hover?(mouse, hint_rect))
      UI.button(out, *variation_rect, 'V', 'Try a line', @session.status == :player && !@dead_at, UI.hover?(mouse, variation_rect))
    end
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
    @input.select(@session.position, Position.parse_square(uci[0, 2])) if uci
  end

  def debug_plan
    @input.toggle_drawing
    [%w[e4 e6], %w[c3 d5], %w[d5 d5], %w[g2 d5]].each_with_index do |route, i|
      @input.toggle(Position.parse_square(route[0]), Position.parse_square(route[1]), BoardInput::COLORS[i])
    end
  end

  def debug_variation
    toggle_analysis
    @analysis.play(@analysis.position.legal_moves.first)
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
        @reply_at = nil
        @line.play(@session.play_reply!, @last_reply_san)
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
