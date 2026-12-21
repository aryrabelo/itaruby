# frozen_string_literal: true

# Issue #6 (FP-G), FAIL-CLOSED side: a `class << base` statement that is
# not a one-constant include/prepend (`attr_accessor` here), or a
# `class << base` the shallow pass does not reach (inside the `if`), makes
# the prepender's class object unreadable: every class-level call runs
# clean and stays silent, including the parent's self-send that only its
# unreadable subclass answers. Only that track: the instance call on the
# last line is a certain NoMethodError and keeps its E0101.
module FguBase
  def self.prepended(base)
    class << base
      attr_accessor :fgu_level
    end
  end
end

module FguGated
  def self.prepended(base)
    if base.name
      class << base
        attr_reader :fgu_gate
      end
    end
  end
end

class FguParent
  def self.fgu_run
    fgu_level
  end
end

class FguCreate < FguParent
  prepend FguBase
end

class FguGate
  prepend FguGated
end

FguCreate.fgu_level = 1
p FguCreate.fgu_level
p FguCreate.fgu_run
p FguGate.fgu_gate
FguCreate.new.fgu_absent
