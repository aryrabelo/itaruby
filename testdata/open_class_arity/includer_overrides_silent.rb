# frozen_string_literal: true

# `self` may be an includer that takes the argument.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
end

class Bow
  include Knot
  def tie(rope) = rope
end
Bow.new.run
