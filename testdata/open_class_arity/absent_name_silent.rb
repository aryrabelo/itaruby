# frozen_string_literal: true

# An open class proves nothing about a name it does not write.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Conjurer
  def conjure = define_method('eit'.reverse) { |rope| rope }
end

class Knot
  extend Conjurer
  conjure
  def run = tie(1)
end
Knot.new.run
