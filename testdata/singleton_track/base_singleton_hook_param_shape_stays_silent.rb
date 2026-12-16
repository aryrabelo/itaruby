# frozen_string_literal: true

# Issue #6 (FP-G), FAIL-CLOSED side (review of #27): a hook whose
# parameter list is not the literal `(base)` shape still receives the
# prepender, so its `class << base; prepend FgpCallable` lands there and
# `FgpCreate.fgp_call` runs clean. The class object stays unknown.
module FgpCallable
  def fgp_call
    :called
  end
end

module FgpBase
  def self.prepended(base, *)
    class << base
      prepend FgpCallable
    end
  end
end

class FgpCreate
  prepend FgpBase
end

p FgpCreate.fgp_call
