# Screenshots on request, for checking the look without touching the window.
# Write a request into mygame/data/shot.txt while the game runs:
#   "room"             the current puzzle
#   "room 7"           puzzle 7
#   "room 7 select"    puzzle 7 with the first piece of the answer selected
#   "room 7 hint"      puzzle 7 with both hints shown
#   "room 7 solve"     puzzle 7 played through to the end
# The game saves mygame/data/shot.png a few frames later and clears the request.
module Snapshot
  WAIT = 20

  def self.update(args)
    st = args.state
    if st.shot_at && Kernel.tick_count >= st.shot_at
      args.outputs.screenshots << { x: 0, y: 0, w: 1280, h: 720, path: 'data/shot.png', r: 0, g: 0, b: 0, a: 0 }
      st.shot_at = nil
      $gtk.write_file('data/shot.txt', '')
      return
    end
    return if st.shot_at || Kernel.tick_count % 30 != 0
    req = $gtk.read_file('data/shot.txt')
    return unless req && !req.strip.empty?
    stage(st.room, req.strip.split(' '))
    st.shot_at = Kernel.tick_count + WAIT
  end

  def self.stage(room, words)
    return unless room && words[0] == 'room'
    room.open(words[1].to_i - 1) if words[1]
    case words[2]
    when 'select' then room.debug_select
    when 'hint' then 2.times { room.action(:hint) }
    when 'solve' then room.debug_solve
    end
  end
end
