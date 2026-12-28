# frozen_string_literal: true

# The macro prepends a module, the class body names nothing.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loose
  def tie(rope) = rope
  def make(rope) = rope
end

module Loosener
  def loosen_tie = prepend(Loose)
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  extend Loosener
  loosen_tie
end
Knot.new.run
