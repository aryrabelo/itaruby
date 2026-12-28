# frozen_string_literal: true

# The class's own hook replaces each method it sees.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1

  def self.method_added(name)
    return if @busy

    @busy = true
    loosen(name)
    @busy = false
  end

  def tie = 1
  def run = tie(1)
end
Knot.new.tie(1)
Knot.new.run
