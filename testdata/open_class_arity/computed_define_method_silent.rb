# frozen_string_literal: true

# Nobody can read the name.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  define_method('eit'.reverse) { |rope| rope }
end
Knot.new.tie(1)
Knot.new.run
