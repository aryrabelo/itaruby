# frozen_string_literal: true

# A stub's own signature is not the one that runs.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = raise(NotImplementedError)
  def run = tie(1)
end

Class.new(Knot) { define_method(:tie) { |rope| rope } }.new.run
