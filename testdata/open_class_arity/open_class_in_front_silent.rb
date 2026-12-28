# frozen_string_literal: true

# An open class before the `def` may define the name itself.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Conjurer
  def conjure = define_method('eit'.reverse) { |rope| rope }
end

class Knot
  extend Macros
  option 1
  def tie = 1
end

class Bow < Knot
  extend Conjurer
  conjure
  def run = tie(1)
end
Bow.new.run
