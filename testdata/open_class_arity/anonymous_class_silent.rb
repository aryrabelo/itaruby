# frozen_string_literal: true

# What an anonymous class defines in a method body is its own. The closed
# class around it keeps its own `tie` and `rope`.
class Knot
  def tie = 1
  def rope = 2

  def build
    Class.new do
      def tie(rope) = rope
    end
  end

  def self.writer = Class.new { attr_writer :rope }

  def data
    Struct.new(:a) { def rope(turns) = turns }
  end

  def peer(other) = other.instance_eval { def tie(rope) = rope }

  def run = [tie, rope]
end
Knot.new.build
Knot.new.data
Knot.new.peer(Object.new)
Knot.new.run
