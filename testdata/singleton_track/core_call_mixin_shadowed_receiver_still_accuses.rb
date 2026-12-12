# frozen_string_literal: true

# Issue #6 (FP-E), CONTROL: inside `module CcmBox`, `Module` names the
# project's own `CcmBox::Module`, so the prepend lands on that class and
# never on the class-object chain. A class object calling `ccm_boxed` is
# a certain NoMethodError.
module CcmBoxed
  def ccm_boxed
    :boxed
  end
end

module CcmBox
  class Module; end
  Module.prepend(CcmBoxed)
end

class CcmPost; end

CcmPost.ccm_boxed
