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
  TITLES = { ghost: 'GHOST ROOM', echo: 'ECHO ROOM', elite: 'ELITE ROOM', shrine: 'SHRINE', boss: 'BOSS' }

  attr_reader :session, :message

  def initialize(game, room)
    @game = game
    @run = game.run
    @room = room
    @puzzles = room[:puzzles]
    @board = BoardView.new(36, 132)
    @tick = 0
    @wrong_in_room = 0
    @phase = 0
    @done_at = nil
    @dead_at = nil
    @next_phase_at = nil
    @gains = nil
    open_phase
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
    if boss?
      say(:boss, "Phase #{@phase + 1} of #{@puzzles.length}. #{boss_taunt}", :light)
    elsif shrine?
      say(:shrine, "A quiet room. #{task_line} Take your time: mistakes cost nothing here.", :good)
    else
      say(:ghost, opening_line)
    end
  end

  def say(who, text, color = :light)
    @speaker = who
    @message = text
    @message_color = color
  end

  def opening_line
    "You played #{played_san} here and it cost you. #{task_line} I'm waiting."
  end

  def boss_taunt
    [
      "In your real game you played #{played_san}. #{task_line}",
      "#{played_san} again? Not this time. #{task_line}",
      "Last phase. This line is longer, and you lost it before. #{task_line}"
    ][[@phase, 2].min]
  end

  def played_san
    puzzle['played'] && puzzle['played']['san']
  end

  def task_line
    case puzzle['kind']
    when 'mate' then "There is mate in #{puzzle['mateIn']}."
    when 'defense' then 'Something was about to hit you.'
    else 'There was a better move.'
    end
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
      move = @session.play_reply!
      say(speaker_enemy, "#{@last_reply_san}. Your move again.") if move
    end
    lantern
    @bad = nil if @bad_until && @tick > @bad_until
    if @gains
      leave if kb.key_down.enter || kb.key_down.space || UI.clicked?(mouse, continue_rect)
    else
      use_hint if kb.key_down.h || UI.clicked?(mouse, hint_rect)
      handle_mouse(mouse) unless @dead_at || @next_phase_at
    end
    render(args.outputs.primitives, mouse)
  end

  def speaker_enemy
    boss? ? :boss : (shrine? ? :shrine : :ghost)
  end

  def lantern
    return unless @run.relic?('lantern') && !@lantern_lit && @session.status == :player && @session.hints.zero?
    return if seconds < LANTERN_SECONDS
    @lantern_lit = true
    @session.hint!
    say(:oracle, 'The Patient Lantern flickers over the piece to move.', :gold)
  end

  def hint_ok?
    @session.status == :player && @session.hints < 2 && @run.items['hint'] > 0 && !@dead_at
  end

  def use_hint
    return unless hint_ok? && @run.use_hint!
    @session.hint!
    @session.hint! if @run.relic?('oracle_eye')
    say(:oracle, @session.hints == 1 ? 'The scroll lights the piece to move.' : 'The scroll shows where it goes.', :gold)
  end

  def leave
    @game.room_done(@room, @gains, seconds: @room_seconds, first_try: @wrong_in_room.zero?, puzzle: puzzle)
  end

  def handle_mouse(mouse)
    return if @session.status != :player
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
    @last_san = san
    case @session.try(move)
    when :wrong then wrong(san, to)
    when :correct
      reply_move = @session.position.move_from_uci(@session.expected)
      @last_reply_san = reply_move ? @session.position.san(reply_move) : @session.expected
      @reply_at = @tick + REPLY_DELAY
      say(:you, "#{san}! Good. Now watch the reply.", :good)
    when :solved then solved(san)
    end
  end

  def wrong(san, to)
    @bad = to
    @bad_until = @tick + FLASH
    if shrine?
      say(:shrine, "#{san}? The shrine forgives it. Look again.", :dim)
      return
    end
    @run.miss(puzzle) if @wrong_here.zero?
    blow = @run.wrong_move!(@wrong_in_room)
    @wrong_here += 1
    @wrong_in_room += 1
    case blow
    when :free then say(:you, "#{san}? Not that. Your Second Wind takes the blow.", :gold)
    when :undo then say(:you, "#{san}? Not that. An undo potion takes the blame; you keep the heart.", :gold)
    when :hurt then say(speaker_enemy, "#{san}? Not that. You lose a heart.", :danger)
    when :phoenix then say(:you, "#{san}... you fall, and the Phoenix Feather lifts you up with 2 hearts.", :gold)
    when :dead
      say(speaker_enemy, "#{san}? That was your last heart. The answer was #{@session.solution_san.join(' ')}.", :danger)
      @dead_at = @tick + DEATH_DELAY
    end
  end

  def solved(san)
    if boss? && @phase < @puzzles.length - 1
      say(:you, "#{san}! Phase #{@phase + 1} broken. The boss staggers...", :good)
      @next_phase_at = @tick + PHASE_DELAY
      return
    end
    @room_seconds = seconds
    @gains = @run.finish_room(@room, @wrong_in_room.zero?, @room_seconds)
    word = boss? ? 'DEFEATED' : (shrine? ? 'HEALED' : 'BANISHED')
    say(:you, "#{san}! #{word}. Press Enter to go on.", :gold)
  end

  # ---- drawing ----

  def hint_rect
    [560, 470, 340, 56]
  end

  def continue_rect
    [916, 470, 340, 56]
  end

  def render(out, mouse)
    out << UI.rect(0, 0, UI::W, UI::H, :bg)
    title = boss? ? @room[:boss][:name] : room_title
    Hud.render(out, @run, title, "FLOOR #{@run.floor_index + 1} · #{TITLES[@room[:type]]}")
    marks = {
      last: @session.last_move, hint: @session.hint_squares, bad: @bad, selected: @selected,
      dests: @selected ? @session.position.legal_moves_from(@selected).map(&:to) : [],
      drag: @drag && @drag[:moved] ? @drag : nil
    }
    @board.render(out, @session.position, marks)
    side = @session.player_color == 'w' ? 'White' : 'Black'
    UI.text(out, 276, 630, "You are #{side} · #{task_short}", 20, :gold, anchor_x: 0.5)
    render_moves(out)
    boss? ? render_boss(out) : render_enemy(out)
    render_dialog(out)
    render_buttons(out, mouse)
    render_footer(out)
  end

  def room_title
    return 'The Shrine' if shrine?
    name = MONSTER_NAMES[puzzle['monster']] || 'Ghost'
    @room[:type] == :elite ? "Elite #{name}" : "The Ghost of Move #{puzzle['moveNumber']}"
  end

  def task_short
    case puzzle['kind']
    when 'mate' then "mate in #{puzzle['mateIn']}"
    when 'defense' then 'spot the danger'
    else 'find the best move'
    end
  end

  def render_moves(out)
    total = @session.player_moves_total
    UI.text(out, 36, 664, 'MOVES', 16, :dim)
    total.times do |i|
      out << UI.rect(100 + i * 28, 662, 22, 22, :ink)
      out << UI.rect(103 + i * 28, 665, 16, 16, i < @session.player_moves_done ? :good : :locked)
    end
    UI.text(out, 516, 664, UI.clock(@gains ? @room_seconds : seconds), 24, :light, anchor_x: 1, font: UI::NUM_FONT)
  end

  def render_enemy(out)
    p = puzzle
    UI.panel(out, 560, 120, 696, 170, :paper, :ink, :paper_edge)
    out << UI.rect(578, 138, 134, 134, :ink)
    sprite = MONSTER_SPRITES[p['monster']] || 'ghost'
    UI.sprite(out, 581, 141, 128, 128, "sprites/monsters/#{sprite}.png")
    name = MONSTER_NAMES[p['monster']] || 'Ghost'
    UI.text(out, 730, 140, "MONSTER · #{name.upcase}", 18, :accent)
    UI.text(out, 730, 160, room_title, 30, :text)
    date = (p['playedAt'] || '')[0, 10]
    born = "Born #{date} in your #{p['timeClass']} game vs #{p['opponent']} (#{p['opponentRating']}). " \
           "You were #{p['color']} and went from #{pct(p['winBefore'])} to #{pct(p['winAfter'])} to win."
    UI.paragraph(out, 730, 200, born, 18, :muted, 500, 24)
  end

  def render_boss(out)
    boss = @room[:boss]
    UI.panel(out, 560, 120, 696, 170, :paper, :ink, :paper_edge)
    out << UI.rect(578, 138, 134, 134, :ink)
    UI.sprite(out, 581, 141, 128, 128, boss[:guardian] ? "sprites/monsters/#{MONSTER_SPRITES[boss[:monster]] || 'ghost'}.png" : 'sprites/monsters/lich.png')
    UI.text(out, 730, 140, "BOSS · FLOOR #{@run.floor_index + 1}", 18, :accent)
    UI.text(out, 730, 160, boss[:name], 30, :text)
    UI.paragraph(out, 730, 198, boss[:about], 18, :muted, 500, 24)
    UI.text(out, 730, 252, 'PHASES', 16, :muted)
    @puzzles.each_with_index do |_, i|
      color = i < @phase || (i == @phase && @gains) ? :good : (i == @phase ? :gold : :locked)
      out << UI.rect(810 + i * 40, 248, 30, 26, :ink)
      out << UI.rect(813 + i * 40, 251, 24, 20, color)
    end
  end

  def pct(x)
    "#{(x.to_f * 100).round}%"
  end

  def render_dialog(out)
    UI.panel(out, 560, 310, 696, 140, :ink, :edge, nil, false)
    who = { ghost: 'GHOST', you: 'YOU', oracle: 'ORACLE', boss: (@room[:boss] || {})[:name].to_s.upcase, shrine: 'SHRINE' }[@speaker] || ''
    UI.text(out, 580, 326, who, 18, @speaker == :you ? :dim : :gold)
    UI.paragraph(out, 580, 348, @message, 20, @message_color, 650, 27)
  end

  def render_buttons(out, mouse)
    label = "Hint scroll  x#{@run.items['hint']}"
    UI.button(out, *hint_rect, 'H', label, hint_ok? && !@gains, UI.hover?(mouse, hint_rect) && hint_ok?)
    if @gains
      UI.button(out, *continue_rect, 'Ent', boss? ? 'Claim your reward' : 'Continue', true, true)
    end
  end

  def render_footer(out)
    if @gains || @dead_at
      UI.text(out, 560, 550, "Solution: #{@session.solution_san.join(' ')}", 20, @gains ? :good : :danger)
    else
      UI.text(out, 560, 550, 'Drag a piece, or click it and then its square.', 18, :dim)
    end
    potions = @run.items['undo']
    note = potions > 0 ? "An undo potion (#{potions} left) takes the blame for your next wrong move." : 'No undo potions: a wrong move costs a heart.'
    note = 'Mistakes cost nothing in the shrine.' if shrine?
    UI.text(out, 560, 590, note, 18, :dim)
    UI.paragraph(out, 560, 626, "#{puzzle['opening'] || 'Unknown opening'} · #{puzzle['gameUrl']}", 16, :locked, 696, 20)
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
