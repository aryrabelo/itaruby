# frozen_string_literal: true

# `self` may be a subclass that includes in a block.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loose
  def tie(rope) = rope
  def make(rope) = rope
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
end

class Bow < Knot
  [Loose].each { |mod| include mod }
end
Bow.new.run
