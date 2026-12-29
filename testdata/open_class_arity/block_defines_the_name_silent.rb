# frozen_string_literal: true

# A block the macro runs on the class writes a second `def`.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  def tie = 1
  def run = tie(1)
  wrap { def tie(rope) = rope }
end
Knot.new.tie(1)
Knot.new.run
