# A single local run, with the previous checkpoint kept until the next write
# succeeds. Only plain JSON crosses the boundary, never Ruby objects or code.
class RunSave
  VERSION = 1
  FILES = ['data/continue-0.json', 'data/continue-1.json']

  def initialize(io)
    @io = io
    @sequence = 0
    @next = 0
  end

  def load
    return unless @io
    entries = []
    FILES.each_with_index do |path, index|
      begin
        raw = @io.read_file(path)
        next unless raw && raw.end_with?('}')
        entry = @io.parse_json(raw)
        next unless entry.is_a?(Hash) && entry.key?('save')
        next unless entry['version'] == VERSION && entry['sequence'].is_a?(Integer)
        entries << [entry['sequence'], index, entry['save']]
      rescue StandardError
        # An interrupted write can leave a partial file.
      end
    end
    entries.sort_by { |item| -item[0] }.each do |sequence, index, data|
      @sequence = [@sequence, sequence].max
      @next = 1 - index
      return if data.nil?
      begin
        return yield(data)
      rescue StandardError => e
        puts "Could not resume checkpoint #{sequence}: #{e}"
      end
    end
    nil
  end

  def write(data)
    return true unless @io
    body = self.class.json(data)
    return true if body == @last
    path = FILES[@next]
    raw = %Q({"version":#{VERSION},"sequence":#{@sequence + 1},"save":#{body}})
    @io.write_file(path, raw)
    return false unless @io.read_file(path) == raw
    @sequence += 1
    @next = 1 - @next
    @last = body
    true
  rescue StandardError => e
    puts "Could not save run: #{e}"
    false
  end

  def clear
    # A newer empty entry also prevents restoring an older run if interrupted.
    return false unless write(nil)
    @last = nil
    write(nil)
  end

  # Convert only game-owned records. Puzzle fields, IDs and move keys stay
  # strings just as they are in the original puzzle files.
  def self.fields(hash)
    result = {}
    hash.each { |key, value| result[key.to_sym] = value }
    result
  end

  # DragonRuby provides parse_json but does not ship Ruby's JSON generator.
  ESCAPES = { '"' => '\"', '\\' => '\\\\', "\n" => '\n', "\r" => '\r', "\t" => '\t',
              "\b" => '\b', "\f" => '\f' }

  def self.json(value)
    case value
    when Hash
      '{' + value.map { |k, v| json(k.to_s) + ':' + json(v) }.join(',') + '}'
    when Array
      '[' + value.map { |v| json(v) }.join(',') + ']'
    when String, Symbol
      text = value.to_s
      if text.include?('"') || text.include?('\\') || text.bytes.any? { |b| b < 32 }
        escaped = String.new
        text.each_char do |c|
          escaped << (ESCAPES[c] || (c.ord < 32 ? '\u00' + c.ord.to_s(16).rjust(2, '0') : c))
        end
        text = escaped
      end
      '"' + text + '"'
    when Integer, Float, TrueClass, FalseClass
      value.to_s
    when NilClass
      'null'
    else
      raise "Unexpected save value #{value.class}"
    end
  end
end
