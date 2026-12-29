# frozen_string_literal: true

# A block evaluated on another object defines the method there.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option 1
  def tie = 1
  def run = tie(1)
  def loosen(peer) = peer.instance_eval { def tie(rope) = rope }
end
peer = Knot.new
Knot.new.loosen(peer)
peer.run
