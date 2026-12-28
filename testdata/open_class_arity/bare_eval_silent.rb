# frozen_string_literal: true

# A string body defines anything.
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
  eval("def #{'eit'.reverse}(rope) = rope")
end
Knot.new.tie(1)
Knot.new.run
