# frozen_string_literal: true

# Issue #6 (FP-G), FAIL-CLOSED side (review of #27): the hook rebinds
# `base` before `class << base`, so `FgrCallable` lands on `FgrOther` and
# `FgrCreate.fgr_call` is a certain NoMethodError. A rebindable `base` is
# unreadable, never an edge: read as one, `fgr_call(id)`'s signature would
# judge this zero-argument call a false E0102. Silence is the accepted
# false negative.
module FgrCallable
  def fgr_call(id)
    id
  end
end

class FgrOther; end

module FgrBase
  def self.prepended(base)
    base = FgrOther
    class << base
      prepend FgrCallable
    end
  end
end

class FgrCreate
  prepend FgrBase
end
FgrCreate.fgr_call
