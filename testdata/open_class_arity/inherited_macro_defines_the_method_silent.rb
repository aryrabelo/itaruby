# frozen_string_literal: true

# The macro is a class method of the superclass.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Base
  def self.loosen_tie = send(:define_method, :tie) { |rope| rope }
end

class Knot < Base
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  loosen_tie
end
Knot.new.run
