# frozen_string_literal: true

# A definer run on another object says nothing about this class, which
# stays as unread as it was: `delay` is on `Object`, where nobody can read it.
Object.send(:define_method, 'yaled'.reverse) { 1 }

class Knot
  def loosen(peer) = peer.singleton_class.class_eval { define_method(:tie) { 1 } }
  def run = delay
end
Knot.new.loosen(Object.new)
Knot.new.run
