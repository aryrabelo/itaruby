# frozen_string_literal: true

# One of two unrelated classes called `Person` in one tree, never loaded
# with `namesake_b.rb`. Its own file runs its own `where`.
module Macros
  def option(*) = nil
end

class Person
  extend Macros
  option 1
  def self.where(id:) = id
  def self.wrong = where(1, id: 2)
end
