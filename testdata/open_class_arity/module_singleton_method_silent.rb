# frozen_string_literal: true

# A module's own class methods reach no includer.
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

Outside = Module.new

module Outside::Tools
  def self.make(rope) = rope
end

class Bow < Knot
  include Outside::Tools
end
Bow.make
