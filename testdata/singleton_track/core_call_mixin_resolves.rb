# frozen_string_literal: true

# Issue #6 (FP-E), RESOLUTION side: a mixin CALLED on `Module` puts its
# methods on every class object and every module object, exactly like
# the `class Module; include M; end` reopening form. gitlab's
# `Module.prepend(InjectEnterpriseEditionModule)` is the shape behind
# every `X.prepend_mod_with(...)`. The three spellings - `prepend`,
# `include` and the `send(:prepend, ...)` unwrap - each resolve below.
module CcmInject
  def ccm_inject(name)
    name
  end
end

module CcmShared
  def ccm_shared
    :shared
  end
end

module CcmSent
  def ccm_sent
    :sent
  end
end

Module.prepend(CcmInject)
Module.include(CcmShared)
Module.send(:prepend, CcmSent)

class CcmPlank; end

module CcmBeam; end

raise "bad" unless CcmPlank.ccm_inject("CcmPlank") == "CcmPlank"
raise "bad" unless CcmBeam.ccm_inject("CcmBeam") == "CcmBeam"
raise "bad" unless CcmPlank.ccm_shared == :shared
raise "bad" unless CcmBeam.ccm_sent == :sent
