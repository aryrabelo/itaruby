# frozen_string_literal: true

# The macro inside `private` replaces the method.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def loose(rope) = rope
  def run = tie(1)
  private(*[loosen(:tie)].grep(Symbol))
end
Knot.new.run
