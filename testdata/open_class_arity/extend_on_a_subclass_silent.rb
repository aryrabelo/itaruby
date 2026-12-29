# frozen_string_literal: true

# An inherited class method extends the subclass, not the class that writes `make`.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

module Loose
  def make(rope) = rope
end

class Knot
  extend Macros
  option 1
  def self.make = 1
  def self.loosen_me = extend(Loose)
  def self.run = make(1)
end

class Bow < Knot
end
Bow.loosen_me
Bow.run
Bow.make(1)
