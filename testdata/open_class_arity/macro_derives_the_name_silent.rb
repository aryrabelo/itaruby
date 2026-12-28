# frozen_string_literal: true

# A macro may define a name it builds from the one it is given.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Flags
  def flag(name) = define_method(:"#{name}_at") { |time| time }
end

class Knot
  extend Flags
  def tied_at = 1
  def run = tied_at(1)
  flag :tied
end
Knot.new.tied_at(1)
Knot.new.run
