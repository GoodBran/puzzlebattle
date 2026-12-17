# A separate game from the displayed position. The caller stays intact,
# including its puzzle clock, playback cursor, hints and annotations.
class PlayOnScreen
  TAKE_BACK = [612, 622, 210, 70]
  SWITCH = [834, 622, 232, 70]
  BACK = [1078, 622, 174, 70]
  RESTART = [1056, 136, 174, 50]
  DRAWS = { stalemate: 'Stalemate', material: 'Insufficient material',
            fifty: 'Fifty-move rule', repetition: 'Threefold repetition' }
  attr_reader :line, :side, :review

  def initialize(game, source, side, parent = game.screen, saved = nil)
    @game = game
    @parent = parent
    @start = source.position
    @last_move = source.last_move
    @side = side
    @board = BoardView.new(48, 116)
    @evaluation = Evaluation.new(game.engine, @board)
    @tick = 0
    if saved
      @reviews = []
      @line = BoardLine.resume(saved['line']) do |line, move|
        if saved['human'][line.index - 1]
          @reviews[line.index - 1] = MoveReview.new(line.previous, move, line.position, line.ending)
        end
      end
      reset_turn(false)
      @input.restore(saved['input'])
    else
      restart
    end
  end

  def save_data
    { kind: 'practice', parent: @parent.save_data, side: @side, line: @line.save_data,
      human: @reviews.first(@line.moves.length).map { |review| !!review }, input: @input.save_data }
  end

  def restart
    @line = BoardLine.new(@start, @last_move)
    @reviews = []
    reset_turn
  end

  def cancel_gesture
    @input.cancel unless @input.promotion
  end

  def my_turn?
    @line.position.turn == @side
  end

  def last_decision
    @line.index - (my_turn? ? 2 : 1)
  end

  def reset_turn(sound = true)
    @error = false
    @board.stop
    @board.flipped = @side == 'b'
    @input = BoardInput.new(@board)
    @review = last_decision >= 0 ? @reviews[last_decision] : nil
    @reply_at = @tick + PuzzleRoom::REPLY_DELAY
    Sfx.play('pick', 0.45) if sound
  end

  def tick(args)
    @tick += 1
    mouse = args.inputs.mouse
    kb = args.inputs.keyboard
    keys = kb.key_down
    if UI.clicked?(mouse, UI.footer(BACK)) || (keys.escape && !@input.promotion && !@input.drawing)
      @game.goto(@parent)
      return
    end
    if keys.r || UI.clicked?(mouse, RESTART)
      restart
    elsif !@line.ending && (keys.x || UI.clicked?(mouse, UI.footer(SWITCH)))
      @side = @side == 'w' ? 'b' : 'w'
      reset_turn
    elsif last_decision >= 0 && (keys.u || UI.clicked?(mouse, UI.footer(TAKE_BACK)))
      @line.seek(last_decision)
      reset_turn
    elsif !@evaluation.toggle?(mouse, keys) && !@input.toolbar?(mouse, keys)
      gesture = @input.update(mouse, kb, @line.position, my_turn? && !@line.ending)
      if gesture
        from, to, slide, promo = gesture
        move = @line.position.legal_moves_from(from).find { |m| m.to == to && m.promo == promo }
        play(move, slide) if move
      end
    end
    reply unless my_turn? || @line.ending || @error
    render(Fx.out, mouse)
  end

  def reply
    score = @game.engine.score(@line.position)
    return unless score && @tick >= @reply_at
    return if @evaluation.hold_capture?(score.best, @tick - @reply_at)
    move = score.best && @line.position.move_from_uci(score.best)
    if move
      play(move, true)
    else
      @error = true
    end
  end

  def play(move, slide)
    mine = my_turn?
    before = @line.position
    @line.play(move)
    @input.clear
    @board.animate(move, before, slide)
    @reply_at = @tick + PuzzleRoom::REPLY_DELAY
    @review = MoveReview.new(before, move, @line.position, @line.ending) if mine
    @reviews[@line.index - 1] = mine ? @review : nil
    capture = before[move.to] || move.flag == :ep
    Sfx.play(capture ? 'capture' : 'place', 0.65, mine ? 1.0 : 0.88)
    if @line.ending == :mate && mine
      Fx.burst(*@board.center(move.to), :gold, 36, glow: true)
      Sfx.play('correct', 0.6)
    elsif capture
      Fx.burst(*@board.center(move.to), :paper_edge, 12, speed: 3, life: 20, size: 5)
    end
  end

  def headline
    return 'Stockfish offline' if @error || !@game.engine.available?
    return my_turn? ? 'Stockfish wins' : 'You win!' if @line.ending == :mate
    return 'Draw' if @line.ending
    return 'Stockfish is thinking...' unless my_turn?
    return 'Choose a piece' if @input.promotion
    @line.position.in_check? ? 'You are in check' : 'Your move'
  end

  def detail
    return 'Return to the dungeon and relaunch to reconnect.' if @error || !@game.engine.available?
    return 'Checkmate' if @line.ending == :mate
    return DRAWS[@line.ending] if @line.ending
    return 'Your run is paused. Practice as long as you like.' if @line.index.zero?
    @line.caption(6)
  end

  def render(out, mouse)
    UI.backdrop(out, 115)
    Hud.render(out, @game.run, 'Play Stockfish')
    marks = @input.highlights
    marks[:last] = @line.last_move
    @evaluation.render_board(out, @line.position, marks, @review)
    @input.render_toolbar(out, mouse)
    UI.panel(out, 610, 116, 642, 190, :panel, :ink, :teal)
    color = @side == 'w' ? 'White' : 'Black'
    UI.sprite(out, 632, 136, 48, 48, "sprites/pieces/#{@side}k.png")
    UI.text(out, 690, 145, "Playing #{color}     /     Practice", 28, :teal)
    UI.button(out, *RESTART, 'R', 'Restart', true, UI.hover?(mouse, RESTART))
    UI.fit(out, 634, 186, headline, 53, :cream, 588, font: UI::TITLE_FONT)
    UI.fit(out, 636, 254, detail, 28, :dim, 582)
    UI.panel(out, 610, 328, 642, 268, :panel, :ink, :edge)
    @evaluation.render(out, mouse, @line)
    render_review(out)
    UI.footer_button(out, mouse, TAKE_BACK, 'U', 'Take back', last_decision >= 0)
    UI.footer_button(out, mouse, SWITCH, 'X', 'Switch sides', !@line.ending)
    UI.footer_button(out, mouse, BACK, 'Esc', 'Back')
  end

  def render_review(out)
    UI.text(out, 636, 348, 'MOVE REVIEW', 26, :gold)
    unless @review && @game.engine.shown?
      title = @game.engine.shown? ? 'Try a move' : 'Review hidden'
      UI.text(out, 634, 391, title, 50, :light)
      hint = if @game.engine.shown? then 'See your grade and compare with the engine.'
             elsif @game.engine.available? then 'Press E to see evaluations and move grades.'
             else 'You can still return to your puzzle with Back.'
             end
      UI.fit(out, 636, 466, hint, 28, :dim, 580)
      return
    end
    review = @review
    label, color = Evaluation::GRADES[review.grade] || ['Checking...', :dim]
    UI.fit(out, 634, 382, "#{review.san}     #{label}", 52, color, 580)
    if review.grade
      UI.fit(out, 636, 453, "Before   #{review.before_score.label}     /     After   #{review.after_score.label}", 29, :light, 572)
      tip = if @line.ending == :repetition && @line.position == review.after then 'This was the third occurrence of the position.'
            elsif review.grade == :brilliant then 'A sound piece sacrifice. You found the top move.'
            elsif review.san.end_with?('#') then 'Checkmate. No legal reply.'
            elsif review.grade == :best then 'You found the top move.'
            elsif review.best_san == review.san then 'The evaluation changed on a deeper look.'
            else "Stockfish preferred   #{review.best_san}"
            end
      UI.fit(out, 636, 493, tip, 28, :dim, 582)
    end
  end
end
