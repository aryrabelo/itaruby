# frozen_string_literal: true

# An inherited class method includes the module in the subclass.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loose
  def tie(rope) = rope
  def make(rope) = rope
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  def self.loosen_all(mod) = include(mod)
end

class Bow < Knot
end
Bow.loosen_all(Loose)
Bow.new.run
