# frozen_string_literal: true

# The class object is patched from outside.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def self.make = 1
end

Knot.singleton_class.class_eval do
  define_method('ekam'.reverse) { |rope| rope }
end
Knot.make(1)
