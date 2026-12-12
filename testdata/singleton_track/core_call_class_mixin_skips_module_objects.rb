# frozen_string_literal: true

# Issue #6 (FP-E), CONTROL: `Class.include(M)` reaches class objects only.
# A module object is an instance of `Module`, whose chain starts one link
# after `Class`, so `CcmCrate.ccm_class_only` is a certain NoMethodError.
module CcmClassOnly
  def ccm_class_only
    :class_only
  end
end

Class.include(CcmClassOnly)

class CcmBin; end

module CcmCrate; end

raise "bad" unless CcmBin.ccm_class_only == :class_only
CcmCrate.ccm_class_only
