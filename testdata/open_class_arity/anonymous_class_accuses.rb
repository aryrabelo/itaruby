# frozen_string_literal: true

# A method only an anonymous class has is not the class's.
class Knot
  def build = Class.new { def tie = 1 }
  def self.writer = Class.new { attr_accessor :rope }
  def run = tie
  def read = rope
end
%i[run read].each do |name|
  Knot.new.public_send(name)
  abort "#{name} did not raise"
rescue NameError
  next
end
