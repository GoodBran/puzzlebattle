# Always available, including while the field guide has paused the run.
class WindowControls
  CANCEL = [358, 406, 264, 66]
  QUIT = [638, 406, 284, 66]

  def initialize(runtime)
    @runtime = runtime
    @web = runtime && runtime.respond_to?(:platform?) && runtime.platform?(:web)
  end

  def fullscreen_rect
    [@hide_exit ? 1188 : 1106, Hud.top + 10, 54, 52]
  end

  def exit_rect
    [1168, Hud.top + 10, 74, 52]
  end

  # Consume input while the confirmation is open so Enter, Escape and
  # clicks cannot reach a room, a promotion picker or a shop underneath.
  def handle?(args, screen, live_run)
    keys = args.inputs.keyboard.key_down
    mouse = args.inputs.mouse
    @hide_exit = @web && (screen.is_a?(TitleScreen) || screen.is_a?(RunEndScreen))
    was_open = @confirm
    if @confirm
      if keys.escape || UI.clicked?(mouse, CANCEL)
        @confirm = false
        Sfx.play('tick', 0.4)
      elsif keys.enter || UI.clicked?(mouse, QUIT)
        @save_failed = block_given? && !yield
        if @web && !@save_failed
          @confirm = false
          return :menu
        end
        @runtime.request_quit unless @save_failed
      end
    elsif !@hide_exit && UI.clicked?(mouse, exit_rect)
      if screen.is_a?(TitleScreen) || screen.is_a?(RunEndScreen)
        @runtime.request_quit
        return true
      end
      screen.cancel_gesture if screen.respond_to?(:cancel_gesture)
      Fx.reset
      @save_failed = false
      @confirm = true
      Sfx.play('tick', 0.4)
    end
    if keys.f11 || (!@confirm && UI.clicked?(mouse, fullscreen_rect))
      @runtime.toggle_window_fullscreen
    end
    return false unless was_open || @confirm
    render_confirm(Fx.out, mouse, live_run)
    true
  end

  def render(out, mouse)
    x, y, w, h = fullscreen_rect
    hot = UI.hover?(mouse, fullscreen_rect)
    full = @runtime && @runtime.window_fullscreen?
    UI.panel(out, x, y, w, h, hot ? :gold : :panel, :ink, hot ? :paper_edge : :inner, false)
    ink = hot ? :ink : :cream
    # Inward corners restore a window. Outward corners expand it.
    side = full ? 1 : -1
    [-1, 1].each do |dx|
      [-1, 1].each do |dy|
        cx = x + w / 2 + dx * (full ? 4 : 12)
        cy = y + h / 2 + dy * (full ? 4 : 12)
        out << UI.rect(cx - 2 + (dx * side < 0 ? -8 : 0), cy - 2, 12, 4, ink)
        out << UI.rect(cx - 2, cy - 2 + (dy * side < 0 ? -8 : 0), 4, 12, ink)
      end
    end
    if hot
      label = full ? 'Exit full screen   F11' : 'Full screen   F11'
      width = UI.width(label, 24).ceil + 28
      UI.panel(out, 1238 - width, y + 60, width, 44, :panel, :ink, :gold, false)
      UI.text(out, 1224, y + 69, label, 24, :cream, anchor_x: 1)
    end
    return if @hide_exit
    hot = UI.hover?(mouse, exit_rect)
    UI.panel(out, *exit_rect, hot ? :danger : :panel, :ink, hot ? :accent : :inner, false)
    UI.text(out, exit_rect[0] + 37, y + 10, @web ? 'Menu' : 'Exit', 27, hot ? :ink : :light, anchor_x: 0.5)
  end

  def render_confirm(out, mouse, live_run)
    UI.backdrop(out, 162)
    UI.panel(out, 312, 164, 656, 358, :panel, :ink, :inner)
    UI.glow(out, 640, 226, 180, :ember, 100)
    UI.sprite(out, 604, 189, 72, 72, 'sprites/pieces/wk.png')
    title = @web ? 'Return to menu?' : 'Exit the game?'
    UI.text(out, 640, 267, title, 52, :gold, anchor_x: 0.5, font: UI::TITLE_FONT)
    message = live_run ? 'Continue from here next time you play.' : 'This practice session will end.'
    message = 'Could not save. Check disk space and retry.' if @save_failed
    UI.text(out, 640, 337, message, 30, @save_failed ? :danger : :light, anchor_x: 0.5)
    UI.button(out, *CANCEL, 'Esc', 'Cancel', true, UI.hover?(mouse, CANCEL))
    label = live_run ? 'Save & exit' : 'Exit game'
    label = live_run ? 'Save & return' : 'Return' if @web
    UI.button(out, *QUIT, 'Ent', @save_failed ? 'Retry save' : label, true, UI.hover?(mouse, QUIT))
  end
end
