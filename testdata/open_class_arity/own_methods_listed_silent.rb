# frozen_string_literal: true

# The class asks for its own methods and replaces them all.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  def tie = 1
  def run = tie(1)
  instance_methods(false).each { |name| loosen(name) }
end
Knot.new.tie(1)
Knot.new.run
