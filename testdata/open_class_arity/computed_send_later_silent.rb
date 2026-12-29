# frozen_string_literal: true

# Nobody can read what is sent to `self`.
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
  def loosen_me = send('dnetxe'.reverse, Loose)
end
knot = Knot.new
knot.loosen_me
knot.run
