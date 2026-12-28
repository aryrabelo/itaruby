# frozen_string_literal: true

# An object defines the method on itself.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)

  def redo_me
    [1].each { def self.tie(rope) = rope }
    tie(1)
  end
end
Knot.new.redo_me
