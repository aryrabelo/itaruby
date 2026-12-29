# frozen_string_literal: true

# Nobody can read which method is sent.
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
  send('nesool'.reverse, 'eit'.reverse)
end
Knot.new.tie(1)
Knot.new.run
