# The pawn at the gate. The firelight and the glint in the crown animate
# separately from the illustration and the interactive menu.
class TitleScreen
  CX = 951
  START = [716, 467, 470, 80]
  CONTINUE = [716, 467, 290, 80]
  NEW_RUN = [1018, 467, 168, 80]
  KEEP = [716, 467, 226, 80]
  REPLACE = [954, 467, 232, 80]
  HELP = [716, 564, 241, 62]
  SOUND = [968, 564, 218, 62]
  IMPORT = [716, 637, 470, 55]

  def initialize(game, confirm_new = false)
    @game = game
    @confirm_new = confirm_new
    @tick = 0
    @monsters = (game.data['puzzles'] || []).map { |p| p['monster'] }.uniq.length
  end

  def tick(args)
    @tick += 1
    out = Fx.out
    Fx.embers(0.32)
    mouse = args.inputs.mouse
    keys = args.inputs.keyboard.key_down
    saved = @game.saved_screen
    actions = @confirm_new ? [KEEP, REPLACE] : (saved ? [CONTINUE, NEW_RUN] : [START])
    can_import = @game.data['web'] && !@confirm_new
    buttons = actions + [HELP, SOUND]
    buttons << IMPORT if can_import
    hot = buttons.find { |rect| UI.hover?(mouse, rect) }
    Sfx.play('tick', 0.35) if hot && hot != @hot
    @hot = hot
    entrance(out)
    emblem(out)
    word(out, 'BLUNDER', 88, :cream)
    word(out, 'DUNGEON', 188, :gold)
    bundled = @game.data['bundled']
    line = bundled ? 'Solve chess puzzles. Defeat the dungeon.' : 'Your chess mistakes became monsters.'
    line = "Saved run    /    #{location(saved)}" if saved
    line = 'Replace your saved run?' if @confirm_new
    line = @game.import_error if @game.import_error
    UI.text(out, CX, 324, line, 31, @confirm_new ? :danger : :light, anchor_x: 0.5)
    unless @game.puzzle_count > 0
      UI.text(out, CX, 426, 'No puzzles found. Run the miner first.', 30, :danger, anchor_x: 0.5)
      return
    end
    count = @game.puzzle_count
    unit = bundled ? 'puzzle' : 'blunder'
    stats = [[count, count == 1 ? unit : unit + 's'], [@monsters, @monsters == 1 ? 'monster' : 'monsters'], [Run::FLOORS, 'floors']]
    if saved
      run = @game.run
      stats = [[run.floor_index + 1, 'floor'], ["#{run.hp}/#{run.max_hp}", 'hearts'], [run.gold, 'gold']]
    end
    stats.each_with_index do |(n, label), i|
      x = CX + (i - 1) * 158
      UI.text(out, x, 374, n.to_s, 48, :gold, anchor_x: 0.5, font: UI::NUM_FONT)
      UI.text(out, x, 416, label, 25, :dim, anchor_x: 0.5)
    end
    if @confirm_new
      UI.button(out, *KEEP, 'Esc', 'Keep run', true, @hot == KEEP)
      UI.button(out, *REPLACE, 'N', 'Start fresh', true, @hot == REPLACE)
    elsif saved
      UI.button(out, *CONTINUE, nil, '', true, true)
      UI.frame(out, *CONTINUE, :cream, 3) if @hot == CONTINUE
      UI.text(out, 741, 483, 'CONTINUE', 41, :text, font: UI::TITLE_FONT)
      UI.text(out, 934, 491, 'Enter', 26, :accent)
      UI.button(out, *NEW_RUN, 'N', 'New run', true, @hot == NEW_RUN)
    else
      UI.button(out, *START, nil, '', true, true)
      UI.frame(out, *START, :cream, 3) if @hot == START
      offset = Fx.gentle? ? 0 : (Math.sin(@tick / 12.0) * 5).round
      UI.text(out, CX - 171 + offset, 482, '>', 42, :accent)
      UI.text(out, CX, 482, 'DESCEND', 42, :text, anchor_x: 0.5, font: UI::TITLE_FONT)
      UI.text(out, CX + 133, 491, 'Enter', 27, :accent)
    end
    UI.button(out, *HELP, 'Tab', 'How to play', true, @hot == HELP)
    UI.button(out, *SOUND, 'M', Sfx.muted? ? 'Sound off' : 'Sound on', true, @hot == SOUND)
    if can_import
      label = bundled ? 'Make puzzles from Chess.com' : "Chess.com   /   #{count} #{count == 1 ? 'puzzle' : 'puzzles'}"
      UI.button(out, *IMPORT, 'I', label, true, @hot == IMPORT)
    end
    if @game.best_streak > 0 || @game.victories > 0
      UI.text(out, CX, can_import ? 695 : 652, "Best streak   #{@game.best_streak}      /      Victories   #{@game.victories}",
              can_import ? 20 : 25, :dim, anchor_x: 0.5)
    end
    return if @game.importing
    if can_import && (keys.i || UI.clicked?(mouse, IMPORT))
      @game.import_games
    elsif UI.clicked?(mouse, HELP)
      @confirm_new = false
      @game.toggle_guide
    elsif UI.clicked?(mouse, SOUND)
      Sfx.toggle_mute
    elsif @confirm_new
      @confirm_new = false if keys.escape || UI.clicked?(mouse, KEEP)
      if keys.n || UI.clicked?(mouse, REPLACE)
        Sfx.play('descend', 0.8)
        @game.new_run
      end
    elsif saved && (keys.n || UI.clicked?(mouse, NEW_RUN))
      Sfx.play('tick', 0.45)
      @confirm_new = true
    elsif UI.clicked?(mouse, actions.first) || keys.enter || keys.space
      Sfx.play('descend', 0.8)
      saved ? @game.continue_run : @game.new_run
    end
  end

  def location(screen)
    case screen
    when MapScreen then 'Dungeon map'
    when ShopScreen then 'The Pawnbroker'
    when ResultScreen then 'Relic choice'
    when PlayOnScreen then 'Stockfish practice'
    else screen.boss? ? 'Boss battle' : 'Puzzle room'
    end
  end

  def entrance(out)
    UI.sprite(out, *UI.scene_rect, 'sprites/scenes/entrance.png')
    return if Fx.gentle?
    left, top = UI.scene_rect
    scale = UI.scene_scale
    [174, 531].each do |x|
      fire = (Math.sin(@tick / 3.0 + x) + Math.sin(@tick / 7.0)) * 18
      UI.glow(out, left + x * scale, top + 370 * scale, (174 + fire.round) * scale, :ember, 88 + fire.to_i)
    end
    shine = ((Math.sin(@tick / 24.0) + 1) * 64).to_i
    [302, 394].each { |x| UI.glow(out, left + x * scale, top + 126 * scale, 100 * scale, :danger, shine) }
    UI.glow(out, left + 350 * scale, top + 54 * scale, 88 * scale, :gold, shine)
  end

  def word(out, text, y, color)
    [[9, :ink], [6, :accent], [3, :inner], [0, color]].each do |off, c|
      UI.text(out, CX, y + off, text, 125, c, anchor_x: 0.5, font: UI::TITLE_FONT)
    end
  end

  def emblem(out)
    UI.sprite(out, CX - 24, 35, 48, 48, 'sprites/pieces/wk.png')
    [-1, 1].each do |side|
      x = CX + side * 55
      out << UI.rect(x - 5, 54, 10, 10, :gold).merge(angle: 45)
      out << UI.rect(side < 0 ? CX - 130 : CX + 70, 58, 60, 3, :inner)
    end
  end
end
