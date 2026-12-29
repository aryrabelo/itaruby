# frozen_string_literal: true

# A computed setter name is never `include`, `extend` or `prepend`.
# Both calls raise ArgumentError on MRI.
module Macros
  def option(*) = nil
end

class Knot
  extend Macros
  option 1
  attr_accessor :rope
  def fill(name, value) = send(:"#{name}=", value)
  def tie = 1
  def run = tie(1)
end

class Bow
  extend Macros
  option 1
  attr_accessor :rope

  def fill(name, value) = public_send("#{name}=", value)
  def tie = 1
  def run = tie(1)
end

[Knot, Bow].each do |made|
  made.new.fill(:rope, 1)
  made.new.run
  abort "#{made} did not raise"
rescue ArgumentError
  next
end
