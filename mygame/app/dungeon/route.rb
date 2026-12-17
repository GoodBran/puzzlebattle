# The floor has at most 3^4 paths. Enumerate them once, then keep only
# paths we can still take. Planning never enters a room or rolls a puzzle.
class FloorRoute
  attr_reader :pins, :steps

  def initialize(floor, start)
    @nodes = floor[:nodes]
    @paths = [[]]
    @current = start
    Run::LAST_COL.times do
      @paths = @paths.flat_map do |path|
        from = path.last || start
        floor[:edges].select { |a, _| a == from }.map { |_, b| path + [b] }
      end
    end
    clear
  end

  def clear
    @pins = []
    @steps = []
  end

  def reachable?(id)
    @paths.any? { |path| path.include?(id) }
  end

  def toggle(id)
    return false unless reachable?(id)
    if @pins.include?(id)
      @pins.delete(id)
      @steps = preview
    else
      @steps = preview(id)
      @pins << id
      @pins = @steps.select { |step| @pins.include?(step) }
    end
    true
  end

  # A new pin takes priority. Keep as many other pins as possible, then
  # favour the path with the fewest lane changes.
  def preview(id = nil)
    candidates = id ? @paths.select { |path| path.include?(id) } : @paths
    return [] if candidates.empty? || (!id && @pins.empty?)
    path = candidates.min_by do |steps|
      changes = 0
      lane = @nodes[@current][:lane]
      kept = 0
      steps.each do |step|
        kept += 1 if @pins.include?(step)
        next_lane = @nodes[step][:lane]
        changes += (lane - next_lane).abs
        lane = next_lane
      end
      # DragonRuby's min_by compares scores with <. Weight a pin above
      # the largest possible lane distance across the entire floor.
      changes - kept * (2 * Run::LAST_COL + 1)
    end
    last = path.reverse.find { |step| step == id || @pins.include?(step) }
    last ? path.first(path.index(last) + 1) : []
  end

  def walk(id)
    @paths = @paths.select { |path| path.first == id }.map { |path| path.drop(1) }
    @current = id
    @pins = @pins.select { |pin| reachable?(pin) }
    @steps = preview
  end
end
