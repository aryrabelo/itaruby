# frozen_string_literal: true

# Which of the two runs is a question of order.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie(rope) = rope
end

class Knot
  def tie = 1
  def run = tie(1)
end

if RUBY_VERSION
  class Knot
    def tie(rope) = rope
  end
end

class Knot
  def tie = 1
end if RUBY_VERSION < '3'
Knot.new.run
