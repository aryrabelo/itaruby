# frozen_string_literal: true

# A private class method called from outside goes to the extended module.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Any
  def method_missing(name, *args) = args
  def respond_to_missing?(*) = true
end

class Knot
  extend Macros
  extend Any
  option 1
  def self.make = 1
  private_class_method :make
end
Knot.make(1)
