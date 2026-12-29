# frozen_string_literal: true

# The name reaches the macro through a constant.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  NAMES = %w[tie].freeze
  def tie = 1
  def run = tie(1)
  NAMES.each { |name| loosen(name) }
end
Knot.new.tie(1)
Knot.new.run
