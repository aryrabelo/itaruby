# frozen_string_literal: true

# `self` in a block another object may run is that object.
class Knot
  def build
    Class.new do
      def self.tie = 1
      me = self
      me.tie
    end
  end
end
Knot.new.build
