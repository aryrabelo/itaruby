# frozen_string_literal: true

# Issue #6 (FP-E), CONTROL: the call-form consult is keyed on the names
# the mixin literally defines. `ccm_injcet` is a misspelling of the one
# name `CcmInjector` installs on every class object, a certain
# NoMethodError, so the class-object track must keep concluding on it.
module CcmInjector
  def ccm_inject(name)
    name
  end
end

Module.prepend(CcmInjector)

class CcmPost; end

CcmPost.ccm_injcet("CcmPost")
