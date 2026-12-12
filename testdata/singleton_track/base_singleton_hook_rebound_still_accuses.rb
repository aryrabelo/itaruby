# frozen_string_literal: true

# Issue #6 (FP-G), CONTROL: the hook rebinds `base` before `class <<
# base`, so `FgrCallable` lands on `FgrOther`, never on the prepender:
# `FgrCreate.fgr_call` is a certain NoMethodError.
module FgrCallable
  def fgr_call
    :called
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
