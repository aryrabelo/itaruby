# frozen_string_literal: true

# The macro names the method, the class body does not.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loosener
  def loosen_tie = define_method(:tie) { |rope| rope }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  extend Loosener
  loosen_tie
end
Knot.new.run
