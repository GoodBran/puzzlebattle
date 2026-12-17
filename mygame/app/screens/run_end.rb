# The final miss is reviewed from the exact ply that cost the last heart.
# Retrying uses a separate session and never changes the finished run.
class RunEndScreen
  NEW_RUN = [612, 621, 390, 70]
  TITLE = [1018, 621, 222, 70]
  PLAY_ON = [1020, 370, 220, 62]

  def initialize(game, room, info)
    @game = game
    @run = game.run
    @room = room
    @info = info
    @tick = 0
    if @run.won?
      Sfx.play('victory', 0.8) unless ELEVEN_MUSIC['victory']
      return
    end

    puzzle = info[:puzzle]
    @board = BoardView.new(48, 116)
    @board.flipped = puzzle['color'] == 'black'
    @input = BoardInput.new(@board)
    @controls = LineControls.new(632, game.engine.available? ? 244 : 280, 586)
    @evaluation = Evaluation.new(game.engine, @board, 302, 600)
    solution = info[:remaining] || puzzle['solution']
    pos = info[:position] || Position.from_fen(puzzle['fen'])
    @challenge = puzzle
    if info[:position] && solution != puzzle['solution']
      @challenge = puzzle.merge('fen' => pos.fen, 'solution' => solution, 'lastMove' => nil,
                                'alsoAccepted' => [], 'alternatives' => {})
    end
    @line = BoardLine.new(pos, info[:last_move])
    solution.each do |uci|
      move = @line.position.move_from_uci(uci)
      break unless move
      @line.play(move)
    end
    @line.seek(0)
  end

  def fireworks
    return if Fx.gentle? || @tick % 40 != 1 || @tick >= 600
    x = 200 + rand(880)
    y = 120 + rand(260)
    Fx.burst(x, y, [:gold, :danger, :good, :light][rand(4)], 40, speed: 7, life: 60, size: 5, glow: true, gravity: 0.08)
    Sfx.play('coin', 0.25, 0.7 + rand * 0.6)
  end

  def cancel_gesture
    @input.cancel if @input
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(@run.won? ? 0.42 : 0.05)
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    if UI.clicked?(mouse, UI.footer(NEW_RUN)) || kb.key_down.enter || kb.key_down.n
      @game.new_run
      return
    end
    if UI.clicked?(mouse, UI.footer(TITLE)) || kb.key_down.t || (kb.key_down.escape && (!@input || (!@input.promotion && !@input.drawing)))
      @game.goto(TitleScreen.new(@game))
      return
    end
    UI.backdrop(out, @run.won? ? 182 : 108)
    if @run.won?
      fireworks
      render_won(out)
    else
      review(mouse, kb)
      render_lost(out, mouse)
    end
    render_stats(out)
    UI.footer_button(out, mouse, NEW_RUN, 'Ent', 'New run')
    UI.footer_button(out, mouse, TITLE, 'T', 'Title')
  end

  def review(mouse, kb)
    keys = kb.key_down
    return if @evaluation.toggle?(mouse, keys)
    if @game.engine.available? && (keys.s || UI.clicked?(mouse, PLAY_ON))
      return if @reply_at || @input.promotion || ended?
      @input.cancel
      @game.goto(PlayOnScreen.new(@game, @practice || @line, @board.flipped ? 'b' : 'w'))
      return
    end
    if keys.r || UI.clicked?(mouse, retry_rect)
      @practice = @practice && !@practice.solved? ? nil : PuzzleSession.new(@challenge)
      @practice_review = nil
      @feedback = @board.flipped ? 'Black to move' : 'White to move'
      @reply_at = nil
      @input = BoardInput.new(@board)
      @board.stop
      @line.seek(0)
      Sfx.play('pick', 0.5)
      return
    end
    if @reply_at
      return if @tick < @reply_at
      return if @evaluation.hold_capture?(@practice.expected, @tick - @reply_at)
      @reply_at = nil
      before = @practice.position
      move = @practice.play_reply!
      @board.animate(move, before)
      @feedback = 'Your move'
      Sfx.play('place', 0.55)
    end
    return if @input.toolbar?(mouse, keys)
    if !@practice
      return if @controls.update(mouse, keys, @line, @board, @input)
      @input.update(mouse, kb, @line.position, false)
      return
    end
    pos = @practice.position
    gesture = @input.update(mouse, kb, pos, !@practice.solved?)
    return unless gesture
    from, to, slide, promo = gesture
    move = @practice.move_for(from, to, promo)
    result = @practice.try(move)
    if @game.engine.available?
      @practice_review = MoveReview.new(pos, move, result == :wrong ? nil : @practice.position)
    end
    if result == :wrong
      @feedback = 'Try another move'
      Sfx.play('deny', 0.4)
      return
    end
    @board.animate(move, pos, slide)
    Sfx.play('correct', 0.6)
    if result == :solved
      @feedback = 'You got it!'
      Fx.burst(*@board.center(to), :good, 32, glow: true)
    else
      @feedback = 'Good move!'
      @reply_at = @tick + PuzzleRoom::REPLY_DELAY
    end
  end

  def ended?
    return @line.ending unless @practice
    @practice.solved? && @practice.position.ending
  end

  def retry_rect
    [612, 370, @game.engine.available? ? 394 : 628, 62]
  end

  def render_lost(out, mouse)
    p = @info[:puzzle]
    foe = if @room && @room[:type] == :boss then @room[:boss][:name]
          else "The #{MONSTER_NAMES[p['monster']] || 'Ghost'}"
          end
    UI.fit(out, 42, 14 - UI.spread, "#{foe} got you", 63, :danger, 1044, font: UI::TITLE_FONT)
    marks = @input.highlights
    marks[:last] = (@practice || @line).last_move
    if !@practice && (move = @line.moves[@line.index])
      marks[:plan] = [[move.from, move.to, :good]] + marks[:plan]
    end
    review = @practice ? @practice_review : (@evaluation.follow(@line) || @info[:review])
    @evaluation.render_board(out, (@practice || @line).position, marks, review)
    @input.render_toolbar(out, mouse)
    UI.panel(out, 612, 116, 628, 234, :panel, :ink, @practice ? :teal : :edge)
    if @practice
      UI.text(out, 638, 142, 'FREE PRACTICE', 26, :teal)
      UI.text(out, 638, 187, @feedback, 52, :light)
      UI.text(out, 638, 256, 'Your run is over. Take as many tries as you like.', 26, :dim)
    else
      UI.text(out, 638, 142, 'THE MOVE YOU MISSED', 26, :dim)
      UI.text(out, 638, 182, @line.notation.first.to_s, 66, :good)
      UI.text(out, 1208, 206, "You tried #{@info[:played]}", 30, :light, anchor_x: 1) if @info[:played]
      @controls.render(out, mouse, @line, 'Step through the answer')
    end
    if @game.engine.available?
      @evaluation.render(out, mouse, @practice || @line, review)
      ended = ended?
      ready = !ended && !@reply_at && !@input.promotion
      label = ended ? (ended == :mate ? 'Checkmate' : 'Draw') : 'Play on'
      UI.button(out, *PLAY_ON, 'S', label, ready, UI.hover?(mouse, PLAY_ON))
    end
    label = @practice && !@practice.solved? ? 'See the answer' : 'Retry this position'
    UI.button(out, *retry_rect, 'R', label, true, UI.hover?(mouse, retry_rect))
  end

  def render_won(out)
    UI.fit(out, 640, 32 - UI.spread, 'The dungeon is quiet', 72, :gold, 898, anchor_x: 0.5, font: UI::TITLE_FONT)
    UI.text(out, 640, 122, "All #{Run::FLOORS} floors cleared. Every boss has fallen.", 32, :light, anchor_x: 0.5)
    @run.floors.each_with_index do |f, i|
      x = 50 + i * 400
      UI.panel(out, x, 200, 380, 150, :panel, :ink, '#5f9a2e')
      UI.sprite(out, x + 20, 235, 72, 72, Bestiary.boss(f[:boss]), a: 175)
      UI.text(out, x + 106, 222, "Floor #{i + 1}", 24, :good)
      UI.paragraph(out, x + 106, 256, f[:boss][:name], 29, :light, 250, 30)
    end
    best = [@game.best_streak, @run.stats[:best_streak]].max
    UI.text(out, 56, 638 + UI.spread, "All-time best streak    #{best}", 32, :teal)
  end

  def render_stats(out)
    s = @run.stats
    attempted = s[:puzzles] + (@run.lost? ? 1 : 0)
    first = attempted > 0 ? "#{(100.0 * s[:first_try] / attempted).round}%" : '-'
    stats = [['Solved', s[:puzzles]], ['First try', first], ['Best streak', s[:best_streak]]]
    stats += [['Rooms', s[:rooms]], ['Gold', @run.gold]] if @run.won?
    stats.each_with_index do |(label, value), i|
      x, y, w = @run.won? ? [50 + i * 240, 388, 220] : [612 + i * 214, 457, 200]
      UI.panel(out, x, y, w, 126, :panel, :ink, :edge)
      UI.text(out, x + w / 2, y + 15, label, 26, :dim, anchor_x: 0.5)
      UI.text(out, x + w / 2, y + 46, value.to_s, 60, :light, anchor_x: 0.5, font: UI::NUM_FONT)
    end
  end
end
