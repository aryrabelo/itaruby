# frozen_string_literal: true

# A class method prepends a module when it is called.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loose
  def tie(rope) = rope
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  def self.loosen_all = prepend(Loose)
end
Knot.loosen_all
Knot.new.tie(1)
Knot.new.run
