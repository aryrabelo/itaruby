# frozen_string_literal: true

# Some other code prepends to a class it is handed.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loose
  def tie(rope) = rope
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
end

def loosen_class(klass) = klass.prepend(Loose)
loosen_class(Knot)
Knot.new.tie(1)
Knot.new.run
