# frozen_string_literal: true

# `self` may be a subclass whose `clamp` is `Comparable`'s.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def clamp = 1
  def run = clamp(self, self)
end

class Bow < Knot
  include Comparable
  def <=>(other) = 0
end
Bow.new.run
