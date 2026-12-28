# frozen_string_literal: true

# The class has a second body inside a block.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

def example = yield

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
end

class Suite
  def self.example = yield
  example do
    class ::Knot
      def tie(rope) = rope
    end
  end
end
Knot.new.tie(1)
Knot.new.run
