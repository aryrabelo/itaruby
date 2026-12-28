# frozen_string_literal: true

# An open class still writes its own `def`s. Every method called at the
# end raises ArgumentError on MRI.
module Macros
  def option(*) = nil
  def wrap(&block) = class_eval(&block)
  def loosen(name) = define_method(name) { |*args| args }
end

class Knot
  extend Macros
  option :color

  def tie(rope, turns = 1) = [rope, turns]
  def hang(rope, height: 1) = [rope, height]
  def drop(rope, **rest) = [rope, rest]
  def plain(rope) = rope
  private :plain
  alias twine tie
  alias_method :string, :tie

  def few = tie
  def many = tie(1, 2, 3)
  def key_for_position = hang(height: 1)
  def one_more_with_key = hang(1, 2, height: 1)
  def key_for_position_rest = drop(height: 1)
  def key_becomes_a_hash = plain(1, height: 2)

  def self.make(rope) = rope
  def self.short = make
  def self.fits = [new.tie(1), new.hang(1, height: 2), new.drop(1, a: 2), new.send(:plain, height: 1)]
end

class Bow < Knot
  def inherited_few = tie
  def self.inherited_short = make
end

class Shut
  def hang(rope, height: 1) = [rope, height]
  def key_for_position = hang(height: 1)
end

Knot.fits
calls = %i[few many key_for_position one_more_with_key key_for_position_rest key_becomes_a_hash].map { |m| [Knot.new, m] }
calls += [[Knot, :short], [Bow.new, :inherited_few], [Bow, :inherited_short], [Shut.new, :key_for_position]]
calls.each do |receiver, name|
  receiver.public_send(name)
  abort "#{name} did not raise"
rescue ArgumentError
  next
end
