# frozen_string_literal: true

# Nobody can read the new name.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def loose(rope) = rope
  def run = tie(1)
  alias :"#{'eit'.reverse}" loose
end
Knot.new.run
