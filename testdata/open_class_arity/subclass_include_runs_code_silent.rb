# frozen_string_literal: true

# `self` may be a subclass a module's hook changed.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Hook
  def self.included(base) = base.define_method('eit'.reverse) { |rope| rope }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
end

class Bow < Knot
  include Hook
end
Bow.new.run
