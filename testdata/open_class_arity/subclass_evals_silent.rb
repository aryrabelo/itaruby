# frozen_string_literal: true

# `self` may be a subclass whose body nobody can read.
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
end

class Bow < Knot
  eval("def #{'eit'.reverse}(rope) = rope")
end
Bow.new.run
