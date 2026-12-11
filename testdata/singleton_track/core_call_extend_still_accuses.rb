# frozen_string_literal: true

# Issue #6 (FP-E), CONTROL: `Module.extend(M)` puts M on `Module`'s OWN
# singleton (`Module.ccm_own` works), never on the objects that are
# instances of `Module`. A class object calling `ccm_own` is a certain
# NoMethodError, so the call-form consult must not record `extend`.
module CcmOwn
  def ccm_own
    :own
  end
end

Module.extend(CcmOwn)

class CcmPost; end

CcmPost.ccm_own
