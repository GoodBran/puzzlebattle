# Shared by the puzzle, free play and post-run review. The bar always describes
# the visible board. The badge is tied to a particular move, even after a reply.
class Evaluation
  GRADES = {
    brilliant: ['!!  Brilliant', :teal], best: ['Best', :good],
    excellent: ['!  Excellent', '#76e6a1'], good: ['Good', '#99ccff'],
    inaccuracy: ['?!  Inaccuracy', :gold], mistake: ['?  Mistake', :ember],
    blunder: ['??  Blunder', :danger]
  }

  def initialize(engine, board, y = 546, width = 610)
    @engine = engine
    @board = board
    @rect = [626, y, width, 38]
    @level = 0.5
  end

  def toggle?(mouse, keys)
    return false unless @engine.available? && (keys.e || UI.clicked?(mouse, @rect))
    @engine.toggle
    Sfx.play('tick', 0.4)
    true
  end

  def follow(line)
    return unless @engine.shown? && line.previous
    if !@review || @review.after != line.position
      @review = MoveReview.new(line.previous, line.moves[line.index - 1], line.position, line.ending)
    end
    @review
  end

  def render_board(out, position, marks, review)
    @board.render(out, position, marks)
    review = nil unless @engine.shown?
    if @rated != review
      @rated = review
      @badge_frames = 0
    end
    return unless review
    review.update(@engine)
    return unless review.grade && !marks[:selected] && !marks[:drag]
    square = review.piece_square(position)
    return unless square && !@board.sliding_to?(square)
    @board.draw_badge(out, square, review.grade, @badge_frames)
    @badge_frames += 1
  end

  # Leave a sacrifice on screen long enough to see its grade before an
  # automatic recapture. Bound the wait even if the engine stalls.
  def hold_capture?(uci, overdue)
    @engine.shown? && @rated && uci && overdue < 40 && @badge_frames < 32 && @rated.captured_by?(uci)
  end

  def render(out, mouse, line, review = nil)
    return unless @engine.available?
    x, y, w, h = @rect
    hot = UI.hover?(mouse, @rect)
    out << UI.rect(x, y, w, h, hot ? :edge : :ink, 200)
    out << UI.rect(x + 6, y + 5, 28, 28, hot ? :gold : :paper)
    UI.text(out, x + 20, y + 6, 'E', 23, :ink, anchor_x: 0.5)
    unless @engine.shown?
      UI.text(out, x + 46, y + 4, 'Show Stockfish evaluation', 26, :dim)
      return
    end

    position = line.position
    ending = line.ending if line.is_a?(BoardLine)
    score = ending ? EngineScore.terminal(position.turn, ending) : @engine.score(position)
    bar(out, score)
    UI.text(out, x + 46, y + 5, 'Stockfish', 25, :dim)
    UI.fit(out, x + 148, y + 2, score ? score.label : '...', 30, :cream, 100)
    if review
      label, color = GRADES[review.grade] || ['Checking...', :dim]
      out << UI.rect(x + w - 166, y + 3, 162, h - 6, color)
      UI.fit(out, x + w - 85, y + 4, label, 26, :ink, 154, anchor_x: 0.5)
      move = review.san
      if review.after_score && review.after.fen != position.fen
        move = "#{move}  >  #{review.after_score.label}"
      end
      UI.fit(out, x + w - 180, y + 4, move, 27, :light, w - 430, anchor_x: 1)
    elsif score
      info = score.depth ? "Depth #{score.depth}     /     + White    - Black" : 'Game over'
      UI.fit(out, x + w - 12, y + 5, info, 24, :dim, 334, anchor_x: 1)
    else
      UI.text(out, x + w - 12, y + 5, 'Evaluating...', 24, :dim, anchor_x: 1)
    end
  end

  def bar(out, score)
    x = @board.x + @board.size + 29
    y = @board.y
    h = @board.size
    # Keep the divider still while thinking instead of bouncing through 0.00.
    @level += (score.white - @level) * (Fx.gentle? ? 1.0 : 0.22) if score
    white = (@level * h).round
    split = @board.flipped ? white : h - white
    out << UI.rect(x - 3, y - 3, 22, h + 6, :ink)
    out << UI.rect(x, y, 16, h, '#35303f')
    out << UI.rect(x, @board.flipped ? y : y + split, 16, white, '#fff4dd') if white > 0
    out << UI.rect(x, y, 16, h, :panel, 135) unless score
    [1, 2, 3].each do |i|
      tick = y + (h * i >> 2)
      size = i == 2 ? 6 : 3
      out << UI.rect(x, tick - 1, size, 2, :paper_edge)
      out << UI.rect(x + 16 - size, tick - 1, size, 2, :paper_edge)
    end
    out << UI.rect(x - 2, y + split - 2, 20, 4, score ? :gold : :locked)
  end
end
