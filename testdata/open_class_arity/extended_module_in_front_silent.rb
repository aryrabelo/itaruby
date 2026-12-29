# frozen_string_literal: true

# An extended module comes before the superclass.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def self.make = 1
end

module Loose
  extend Macros
  option 1
  def make(rope) = rope
end

class Bow < Knot
  extend Loose
end
Bow.make(1)
