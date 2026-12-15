# The puzzle room: one of your mined puzzles on the board, the monster it
# feeds, and what happens when you move. Phase 1 plays the puzzles in order;
# the dungeon run around them comes in phase 2.

class Room
  MAX_HP = 4
  REPLY_DELAY = 36
  FLASH = 40
  MONSTER_SPRITES = {
    'forkSpider' => 'spider', 'loosePieceGoblin' => 'goblin', 'pinSerpent' => 'serpent', 'panicImp' => 'imp'
  }
  MONSTER_NAMES = {
    'backRankSpecter' => 'Back-Rank Specter', 'matingWraith' => 'Mating Wraith', 'forkSpider' => 'Fork Spider',
    'pinSerpent' => 'Pin Serpent', 'discoveryMimic' => 'Discovery Mimic', 'loosePieceGoblin' => 'Loose-Piece Goblin',
    'panicImp' => 'Panic Imp', 'hourglassGolem' => 'Hourglass Golem', 'shadowOoze' => 'Shadow Ooze'
  }
  BUTTONS = [
    [:hint, 'H', 'Hint'], [:retry, 'R', 'Retry'], [:prev, 'P', 'Back'], [:next, 'N', 'Next']
  ]

  attr_reader :session, :index, :hp, :gold, :message

  def initialize(puzzles, source)
    @puzzles = puzzles
    @source = source
    @board = BoardView.new(36, 132)
    @hp = MAX_HP
    @gold = 0
    @banished = 0
    @tick = 0
    open(0)
  end

  def open(i)
    return if @puzzles.empty?
    @index = i % @puzzles.length
    @session = PuzzleSession.new(@puzzles[@index])
    @board.flipped = @session.player_color == 'b'
    @selected = nil
    @drag = nil
    @bad = nil
    @reply_at = nil
    @lost = false
    say(:ghost, opening_line)
  end

  def puzzle
    @puzzles[@index]
  end

  def say(who, text, color = :light)
    @speaker = who
    @message = text
    @message_color = color
  end

  def opening_line
    p = puzzle
    "You played #{p['played'] && p['played']['san']} here and it cost you. #{task_line} I'm waiting."
  end

  def task_line
    p = puzzle
    case p['kind']
    when 'mate' then "There is mate in #{p['mateIn']}."
    when 'defense' then 'Something was about to hit you.'
    else 'There was a better move.'
    end
  end

  # ---- input ----

  def tick(args)
    @tick += 1
    handle_keys(args.inputs.keyboard)
    handle_mouse(args.inputs.mouse)
    if @reply_at && @tick >= @reply_at
      @reply_at = nil
      move = @session.play_reply!
      say(:ghost, "#{move ? @last_reply_san : '...'}. Your move again.") if move
    end
    @bad = nil if @bad_until && @tick > @bad_until
    render(args.outputs.primitives)
  end

  def handle_keys(kb)
    action(:hint) if kb.key_down.h
    action(:retry) if kb.key_down.r
    action(:next) if kb.key_down.n || kb.key_down.right
    action(:prev) if kb.key_down.p || kb.key_down.left
  end

  def action(name)
    case name
    when :hint
      return if @session.status != :player || @lost
      before = @session.hints
      @session.hint!
      if @session.hints > before
        say(:oracle, @session.hints == 1 ? 'The oracle lights the piece to move.' : 'The oracle shows where it goes.', :good)
      end
    when :retry then open(@index)
    when :next
      @hp = MAX_HP if @lost
      open(@index + 1)
    when :prev then open(@index - 1)
    end
  end

  def handle_mouse(mouse)
    BUTTONS.each_with_index do |(name, _, _), i|
      bx, by, bw, bh = button_rect(i)
      action(name) if mouse.click && UI.inside?(mouse.click, bx, by, bw, bh)
    end
    return if @session.status != :player || @lost

    if mouse.click
      sq = @board.square_at(mouse.click)
      if sq && @selected && sq != @selected && !own_piece?(sq)
        attempt(@selected, sq)
        @selected = nil
      elsif sq && own_piece?(sq)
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

  def attempt(from, to)
    pos = @session.position
    candidates = pos.legal_moves_from(from).select { |m| m.to == to }
    return if candidates.empty?
    move = candidates.find { |m| m.promo.nil? || m.promo == @session.promotion_for(from, to) } || candidates.first
    san = pos.san(move)
    result = @session.try(move)
    case result
    when :wrong
      @hp -= 1
      @bad = to
      @bad_until = @tick + FLASH
      if @hp <= 0
        @lost = true
        say(:ghost, "#{san}? Wrong again. I win this time. The answer was #{@session.solution_san.join(' ')}. Press N to go on.", :danger)
      else
        say(:ghost, "#{san}? Not that. You lose a heart.", :danger)
      end
    when :correct
      reply = @session.expected
      reply_move = @session.position.move_from_uci(reply)
      @last_reply_san = reply_move ? @session.position.san(reply_move) : reply
      @reply_at = @tick + REPLY_DELAY
      say(:you, "#{san}! Good. Now watch the reply.", :good)
    when :solved
      reward = [20 - 5 * @session.hints, 5].max
      @gold += reward
      @banished += 1
      say(:you, "#{san}! BANISHED. +#{reward} gold. Press N for the next ghost.", :gold)
    end
  end

  # ---- drawing ----

  def button_rect(i)
    [560 + i * 176, 470, 160, 56]
  end

  def render(out)
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    if @puzzles.empty?
      UI.text(out, 640, 320, 'No puzzles yet. Run the miner, then copy puzzles.json into mygame/data/.', 22, :light, anchor_x: 0.5)
      return
    end
    render_header(out)
    marks = {
      last: @session.last_move, hint: @session.hint_squares, bad: @bad, selected: @selected,
      dests: @selected ? @session.position.legal_moves_from(@selected).map(&:to) : [],
      drag: @drag && @drag[:moved] ? @drag : nil
    }
    @board.render(out, @session.position, marks)
    side = @session.player_color == 'w' ? 'White' : 'Black'
    UI.text(out, 36 + 240, 630, "You are #{side} · #{task_short}", 20, :gold, anchor_x: 0.5)
    render_enemy(out)
    render_dialog(out)
    render_buttons(out)
    render_footer(out)
  end

  def task_short
    p = puzzle
    case p['kind']
    when 'mate' then "mate in #{p['mateIn']}"
    when 'defense' then 'spot the danger'
    else 'find the best move'
    end
  end

  def render_header(out)
    UI.panel(out, 24, 20, 1232, 80, :panel, :ink, :edge)
    UI.text(out, 48, 34, 'BLUNDER DUNGEON · YOUR GHOSTS', 18, :dim)
    UI.text(out, 48, 50, "Ghost #{@index + 1} of #{@puzzles.length}", 40, :gold, font: UI::NUM_FONT)
    total = @session.player_moves_total
    UI.text(out, 380, 34, 'MOVES', 18, :dim)
    total.times do |i|
      color = i < @session.player_moves_done ? :good : :locked
      out << UI.rect(380 + i * 30, 60, 22, 22, :ink)
      out << UI.rect(383 + i * 30, 63, 18, 16, color)
    end
    UI.text(out, 560, 34, 'BANISHED', 18, :dim)
    UI.text(out, 560, 50, @banished.to_s, 36, :light, font: UI::NUM_FONT)
    UI.text(out, 980, 34, 'HP', 18, :dim)
    MAX_HP.times do |i|
      out << UI.rect(980 + i * 30, 58, 24, 24, :ink)
      out << UI.rect(983 + i * 30, 61, 18, 18, i < @hp ? :danger : :panel)
    end
    UI.text(out, 1140, 34, 'GOLD', 18, :dim)
    UI.text(out, 1140, 50, @gold.to_s, 36, :gold, font: UI::NUM_FONT)
  end

  def render_enemy(out)
    p = puzzle
    UI.panel(out, 560, 120, 696, 170, :paper, :ink, :paper_edge)
    out << UI.rect(578, 138, 134, 134, :ink)
    sprite = MONSTER_SPRITES[p['monster']] || 'ghost'
    UI.sprite(out, 581, 141, 128, 128, "sprites/monsters/#{sprite}.png")
    name = MONSTER_NAMES[p['monster']] || 'Ghost'
    UI.text(out, 730, 140, "MONSTER · #{name.upcase}", 18, :accent)
    UI.text(out, 730, 160, "The Ghost of Move #{p['moveNumber']}", 30, :text)
    date = (p['playedAt'] || '')[0, 10]
    born = "Born #{date} in your #{p['timeClass']} game vs #{p['opponent']} (#{p['opponentRating']}). " \
           "You were #{p['color']} and went from #{pct(p['winBefore'])} to #{pct(p['winAfter'])} to win."
    UI.paragraph(out, 730, 200, born, 18, :muted, 500, 24)
  end

  def pct(x)
    "#{(x.to_f * 100).round}%"
  end

  def render_dialog(out)
    UI.panel(out, 560, 310, 696, 140, :ink, :edge, nil, false)
    who = { ghost: 'GHOST', you: 'YOU', oracle: 'ORACLE' }[@speaker] || ''
    UI.text(out, 580, 326, who, 18, @speaker == :ghost ? :gold : :dim)
    UI.paragraph(out, 580, 348, @message, 20, @message_color, 650, 27)
  end

  def render_buttons(out)
    BUTTONS.each_with_index do |(name, key, label), i|
      bx, by, bw, bh = button_rect(i)
      disabled = name == :hint && (@session.status != :player || @lost || @session.hints >= 2)
      UI.panel(out, bx, by, bw, bh, disabled ? :panel : :paper, :ink, disabled ? nil : :paper_edge)
      out << UI.rect(bx + 12, by + 12, 32, 32, disabled ? :locked : :gold)
      UI.text(out, bx + 28, by + 16, key, 20, :ink, anchor_x: 0.5)
      UI.text(out, bx + 56, by + 17, label, 20, disabled ? :dim : :text)
    end
  end

  def render_footer(out)
    sol = @session.solved? || @lost ? "Solution: #{@session.solution_san.join(' ')}" : 'Drag a piece, or click it and then its square.'
    UI.text(out, 560, 550, sol, 18, @session.solved? ? :good : :dim)
    UI.paragraph(out, 560, 590, "#{puzzle['opening'] || 'Unknown opening'} · game link: #{puzzle['gameUrl']}", 18, :dim, 696, 22)
    UI.text(out, 560, 660, "Puzzles from #{@source}", 18, :locked)
  end
end

# Hooks for Snapshot (app/dev/snapshot.rb) to stage a screen.
class Room
  def debug_select
    uci = @session.expected
    @selected = Position.parse_square(uci[0, 2]) if uci
  end

  def debug_solve
    while @session.status != :solved
      if @session.status == :opponent
        @session.play_reply!
      else
        uci = @session.expected
        from = Position.parse_square(uci[0, 2])
        to = Position.parse_square(uci[2, 2])
        attempt(from, to)
      end
    end
  end
end
