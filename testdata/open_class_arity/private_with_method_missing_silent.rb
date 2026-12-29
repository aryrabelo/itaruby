# frozen_string_literal: true

# A private method called from outside goes to `method_missing`.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def self.method_missing(name, *args) = args
  def self.respond_to_missing?(*) = true
  def self.make = 1
  private_class_method :make
end
Knot.make(1)
