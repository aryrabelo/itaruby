# frozen_string_literal: true

# Issue #6 (FP-E), ACCUSATION side: the mixin `Module.prepend` installs
# carries a REAL signature, so resolving through it is checkable
# knowledge and not merely silence. `ccm_need` takes one argument; the
# zero-argument call on the class object is an E0102 MRI really raises.
module CcmNeeds
  def ccm_need(width)
    width
  end
end

Module.prepend(CcmNeeds)

class CcmBoard; end

CcmBoard.ccm_need
