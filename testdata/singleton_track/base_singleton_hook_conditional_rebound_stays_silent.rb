# frozen_string_literal: true

# Issue #6 (FP-G), FAIL-CLOSED side (review of #27): the hook can rebind
# `base`, but the rebind does not run for a named class, so `FgcCallable`
# lands on the prepender and `FgcCreate.fgc_call` runs clean. A hook that
# can rebind `base` must leave the class object unknown, never closed.
module FgcCallable
  def fgc_call
    :called
  end
end

class FgcOther; end

module FgcBase
  def self.prepended(base)
    base = FgcOther if base.name.nil?
    class << base
      prepend FgcCallable
    end
  end
end

class FgcCreate
  prepend FgcBase
end

p FgcCreate.fgc_call
