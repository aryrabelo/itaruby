# frozen_string_literal: true

# The definer inside `private` replaces the method.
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
  private define_method(:tie) { |rope| rope }
end
Knot.new.run
