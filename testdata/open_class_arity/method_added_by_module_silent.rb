# frozen_string_literal: true

# The hook comes from an extended module.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Hook
  def method_added(name)
    return if @busy

    @busy = true
    define_method(name) { |*args| args }
    @busy = false
  end
end

class Knot
  extend Macros
  extend Hook
  option 1
  def tie = 1
  def run = tie(1)
end
Knot.new.tie(1)
Knot.new.run
