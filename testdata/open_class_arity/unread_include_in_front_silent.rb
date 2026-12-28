# frozen_string_literal: true

# `Comparable#clamp` comes before the superclass's.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def clamp = 1
end

class Bow < Knot
  include Comparable
  def <=>(other) = 0
  def run = clamp(self, self)
end
Bow.new.run
