# frozen_string_literal: true

# A registered block runs on the class.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

HOOKS = {}
def HOOKS.run_load_hooks(name, base) = base.class_eval(&fetch(name))

HOOKS[:knot] = proc { define_method('eit'.reverse) { |rope| rope } }

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
end

HOOKS.run_load_hooks(:knot, Knot)
Knot.new.tie(1)
Knot.new.run
