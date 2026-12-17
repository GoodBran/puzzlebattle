# Desktop launcher. The game and the UCI process have independent event loops.
# One private folder per launch keeps game sessions and late replies separate.
require 'fileutils'
require 'tmpdir'
require 'open3'
require 'timeout'

class StockfishWorker
  def self.command
    path = ENV['STOCKFISH_PATH']
    return nil if path == 'off'
    if path.nil? || path.empty?
      dirs = ENV.fetch('PATH', '').split(File::PATH_SEPARATOR) + %w[/opt/homebrew/bin /usr/local/bin]
      path = dirs.map { |d| File.join(d, 'stockfish') }.find { |f| File.file?(f) && File.executable?(f) }
      path ||= Dir[File.expand_path('../miner/node_modules/stockfish/bin/stockfish-*-lite-single.js', __dir__)].first
    end
    return nil unless path
    path.end_with?('.js') ? ['node', path] : [path]
  end

  def initialize(command)
    exe, *args = command
    @input, @output, @process = Open3.popen2([exe, exe], *args)
    @input.sync = true
    @input.puts 'uci'
    Timeout.timeout(6) { loop { break if @output.readline.strip == 'uciok' } }
    @input.puts 'setoption name Hash value 32', 'isready'
    Timeout.timeout(6) { loop { break if @output.readline.strip == 'readyok' } }
  rescue StandardError
    close
    raise
  end

  # Keep the last complete principal variation, never an aspiration bound.
  # The score is relative to the side to move. The game converts it once.
  def analyse(fen)
    @input.puts "position fen #{fen}", 'go depth 14 movetime 300'
    score = nil
    Timeout.timeout(4) do
      loop do
        line = @output.readline
        break if line.start_with?('bestmove ')
        next if line.include?('bound')
        match = line.match(/\Ainfo depth (\d+) .*?score (cp|mate) (-?\d+) .*?pv ([a-h][1-8][a-h][1-8][qrbn]?)\b/)
        score = match.captures.join(' ') if match
      end
    end
    score || raise('Stockfish returned no scored move')
  end

  def serve(directory, game_pid)
    request = File.join(directory, 'request')
    response = File.join(directory, 'response')
    loop do
      result = Process.wait2(game_pid, Process::WNOHANG)
      return result.last if result
      sleep 0.025
      next unless File.file?(request)
      # A trailing newline commits a complete request. Only accept a single
      # FEN, with no additional UCI commands, even on a partial file read.
      data = File.binread(request, 160)
      next unless data && data.match?(/\A[prnbqkPRNBQK1-8\/]+ [wb] [-KQkq]+ (?:-|[a-h][36]) \d+ \d+\n\z/)
      File.unlink(request)
      File.write(response + '.new', data + analyse(data.chomp))
      File.rename(response + '.new', response)
    end
  rescue StandardError => e
    warn "Stockfish unavailable: #{e.message}"
    File.write(response, 'offline')
    close
    Process.wait2(game_pid).last
  end

  def close
    return unless @process
    @input.puts('quit') rescue nil
    @input.close
    @output.close
    unless @process.join(0.5)
      Process.kill('TERM', @process.pid) rescue nil
      @process.join(0.5)
    end
    @process = nil
  end
end

if $PROGRAM_NAME == __FILE__
  game = File.expand_path('../mygame', __dir__)
  runtime = File.expand_path('../dragonruby-gtk-macos/dragonruby-macos', __dir__)
  command = StockfishWorker.command
  begin
    fish = StockfishWorker.new(command) if command
  rescue StandardError => e
    warn "Starting without Stockfish: #{e.message}"
  end
  exec('./dragonruby', game, *ARGV, chdir: runtime) unless fish
  begin
    tmp = File.join(game, 'tmp')
    FileUtils.mkdir_p(tmp)
    Dir.mktmpdir('fish-', tmp) do |directory|
      pid = Process.spawn('./dragonruby', game, '--fish', File.basename(directory), *ARGV, chdir: runtime)
      status = fish.serve(directory, pid)
      exit(status.exitstatus || 1)
    end
  ensure
    fish.close
  end
end
