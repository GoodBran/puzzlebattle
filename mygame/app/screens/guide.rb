# Shown in place of ticking the current screen, so a room's clock and
# opponent stop while reading. The game keeps its screen and music.
class Guide
  CLOSE = [958, 612, 257, 62]
  SOUND = [64, 612, 236, 62]
  EFFECTS = [316, 612, 296, 62]
  LEAVE = [628, 612, 314, 62]
  BOARDS = [80, 478, 542, 46]
  CONTROLS = [
    ['Move', 'Drag a piece or click two squares.'],
    ['Right drag', 'Draw an arrow. Repeat to erase.'],
    ['Right click', 'Mark a square. Left click clears.'],
    ['P', 'Draw with the left button and choose a color.'],
    ['Z  /  C', 'Undo the last mark or clear all.'],
    ['V', 'Try a line with both sides. V returns.'],
    ['<  /  >', 'Step through a line with the arrow keys.'],
    ['H', 'Spend a scroll for a hint.']
  ]

  def initialize(game, run)
    @game = game
    @run = run
  end

  def tick(args)
    if @boards
      if @boards.tick(args)
        @boards = nil
        render(Fx.out, args.inputs.mouse)
      end
      return
    end
    keys = args.inputs.keyboard.key_down
    mouse = args.inputs.mouse
    if keys.escape || keys.enter || UI.clicked?(mouse, UI.footer(CLOSE))
      @game.toggle_guide
      return
    end
    if @run && UI.clicked?(mouse, UI.footer(LEAVE))
      if @confirm_leave
        @discard_failed = !@game.abandon_run
        return
      end
      @confirm_leave = true
      Sfx.play('deny', 0.3)
    end
    Sfx.toggle_mute if UI.clicked?(mouse, UI.footer(SOUND))
    Fx.toggle_gentle if keys.f || UI.clicked?(mouse, UI.footer(EFFECTS))
    if keys.b || UI.clicked?(mouse, BOARDS)
      @boards = BoardPicker.new(mouse)
      @confirm_leave = false
      Sfx.play('tick', 0.4)
      @boards.render(Fx.out, mouse)
      return
    end
    render(Fx.out, mouse)
  end

  def render(out, mouse)
    UI.backdrop(out)
    Fx.embers(0.08)
    UI.text(out, 56, 24 - UI.spread, 'Field guide', 62, :gold, font: UI::TITLE_FONT)
    UI.text(out, 1078, 38 - UI.spread, @run ? 'RUN PAUSED' : 'BLUNDER DUNGEON', 28, :dim, anchor_x: 1)
    UI.panel(out, 58, 114, 588, 470, :panel, :ink, :edge)
    UI.text(out, 82, 136, 'At the board', 36, :light)
    controls = CONTROLS
    if @game.engine.available?
      controls += [['S', 'Play on against Stockfish. Esc returns.'], ['E', 'Show or hide the bar and move grades.']]
    end
    controls.each_with_index do |(key, label), i|
      y = 186 + i * (controls.length == 10 ? 29 : 37)
      UI.text(out, 82, y, key, 25, :gold)
      UI.fit(out, 200, y, label, 25, :light, 416)
    end
    UI.button(out, *BOARDS, 'B', "Board colors     /     #{BoardView.theme}", true, UI.hover?(mouse, BOARDS))
    [['Shift   green', 0], ['Ctrl   red', 1], ['Alt   blue', 2]].each do |str, i|
      UI.text(out, 84 + i * 190, 534, str, 24, BoardInput::COLORS[i + 1])
    end
    UI.panel(out, 662, 114, 558, 470, :panel, :ink, :edge)
    UI.text(out, 686, 136, 'Survive three floors', 36, :light)
    UI.paragraph(out, 686, 187, 'Pick a lit room or press its number. Right-click to pin a path. Enter walks one step. Defeat the boss to descend.', 25, :dim, 508, 28)
    if @run && !@run.relics.empty?
      UI.text(out, 686, 290, 'Your relics', 29, :gold)
      @run.relics.each_with_index do |id, i|
        r = RELICS[id]
        y = 328 + i * 29
        UI.sprite(out, 686, y, 24, 24, "sprites/items/#{r[:icon]}.png")
        UI.fit(out, 720, y, "#{r[:name]}    /    #{r[:desc]}", 24, :light, 470)
      end
    else
      [['heart', 'A wrong move costs a heart. Shrines let you retry freely and heal on a solve.'],
       ['potion', 'An undo potion automatically absorbs one mistake. Buy more in shops.'],
       ['scroll', 'Solve three puzzles in a row on your first try to earn another hint.'],
       ['lantern', 'Beat an elite or a boss to choose a relic. It lasts until the run ends.']].each_with_index do |(icon, desc), i|
        y = 290 + 69 * i
        UI.sprite(out, 686, y + 5, 38, 38, "sprites/items/#{icon}.png")
        UI.paragraph(out, 738, y, desc, 24, :light, 456, 26)
      end
    end
    UI.footer_button(out, mouse, SOUND, 'M', Sfx.muted? ? 'Sound off' : 'Sound on')
    UI.footer_button(out, mouse, EFFECTS, 'F', Fx.gentle? ? 'Gentle effects' : 'Full effects')
    if @run
      label = @confirm_leave ? 'Discard saved run?' : 'End run'
      UI.footer_button(out, mouse, LEAVE, nil, @discard_failed ? 'Retry discard' : label)
    end
    UI.footer_button(out, mouse, CLOSE, 'Tab', @run ? 'Resume' : 'Back')
  end
end
