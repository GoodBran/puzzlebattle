# A small seeded random number generator (xorshift32), so a run's map and
# puzzles come out the same in DragonRuby and in the CRuby tests.
class Rng
  MASK = 0xffffffff

  def initialize(seed)
    @s = (seed.to_i & MASK)
    @s = 0x9e3779b9 if @s == 0
  end

  def state
    @s
  end

  def next_u32
    x = @s
    x ^= (x << 13) & MASK
    x ^= x >> 17
    x ^= (x << 5) & MASK
    @s = x & MASK
  end

  # 0 <= int(n) < n
  def int(n)
    return 0 if n <= 1
    next_u32 % n
  end

  def chance(p)
    int(10_000) < (p * 10_000).to_i
  end

  def pick(list)
    list.empty? ? nil : list[int(list.length)]
  end

  def shuffle(list)
    out = list.dup
    (out.length - 1).downto(1) do |i|
      j = int(i + 1)
      out[i], out[j] = out[j], out[i]
    end
    out
  end
end
