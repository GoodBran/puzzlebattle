# Every Lichess echo puzzle (mygame/puzzles/echo.json) plays through to the
# end in the game's own rules. Run: ruby tools/test_echo.rb
require 'minitest/autorun'
require 'json'
$LOAD_PATH.unshift(File.expand_path('../mygame', __dir__))
require 'app/chess/position'
require 'app/puzzles/session'

class EchoTest < Minitest::Test
  PUZZLES = JSON.parse(File.read(File.expand_path('../mygame/puzzles/echo.json', __dir__)))['puzzles']

  def test_every_echo_solves
    PUZZLES.each do |p|
      s = PuzzleSession.new(p)
      result = nil
      loop do
        move = s.position.move_from_uci(s.expected)
        refute_nil move, "#{p['id']}: #{s.expected} is not legal"
        result = s.try(move)
        break if result == :solved
        assert_equal :correct, result, p['id']
        s.play_reply!
      end
      assert s.solved?, p['id']
    end
  end

  def test_each_floor_has_every_monster
    3.times do |f|
      here = PUZZLES.select { |p| p['floor'] == f }.map { |p| p['monster'] }.uniq
      assert_operator here.length, :>=, 8, "floor #{f}"
    end
  end
end
