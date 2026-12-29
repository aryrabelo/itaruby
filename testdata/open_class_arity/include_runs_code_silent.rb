# frozen_string_literal: true

# The module's hook replaces the method.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Hook
  def self.included(base) = base.define_method(:tie) { |rope| rope }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  include Hook
end
Knot.new.tie(1)
Knot.new.run
