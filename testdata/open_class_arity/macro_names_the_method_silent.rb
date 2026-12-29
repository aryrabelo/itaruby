# frozen_string_literal: true

# The body hands the method's name to a macro, which replaces it.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  def tie = 1
  def run = tie(1)
  loosen :tie
end
Knot.new.tie(1)
Knot.new.run
