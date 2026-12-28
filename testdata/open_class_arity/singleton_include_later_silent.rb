# frozen_string_literal: true

# An instance opens its own singleton class.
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

  def loosen_me
    class << self
      include Loose
    end
  end
end
knot = Knot.new
knot.loosen_me
knot.run
