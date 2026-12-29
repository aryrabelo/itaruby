# frozen_string_literal: true

# A splat, `**` or a computed key hides the count.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie(rope, turns = 1) = [rope, turns]
  def pair(rope, other) = [rope, other]
  def splat(ropes) = pair(*ropes)
  def options(opts) = tie(**opts)
  def key(name) = pair(1, name => 2)
end
Knot.new.splat([1, 2])
Knot.new.options({ a: 1 })
Knot.new.key(:a)
