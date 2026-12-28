# frozen_string_literal: true

# The project's own `before_action` runs its block on the class.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def loose(rope) = rope
  def run = tie(1)
  def self.before_action = yield
  before_action { define_method(:tie) { |rope| rope } }
end
Knot.new.run
