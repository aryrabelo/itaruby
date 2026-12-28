# frozen_string_literal: true

# In a closed class too, two bodies leave the keywords unread.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  def tie(rope, **rest) = [rope, rest]
end

class Knot
  def run = tie(1, height: 2)
end

if RUBY_VERSION < '3'
  class Knot
    def tie(rope) = rope
  end
end
Knot.new.run
