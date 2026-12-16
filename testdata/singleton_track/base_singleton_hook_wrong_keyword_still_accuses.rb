# frozen_string_literal: true

# Issue #6 (FP-G), CONTROL: Ruby runs `included` on `include` only. This
# class PREPENDS the module, so its hook never runs and `fgk_call` is a
# certain NoMethodError on the class object.
module FgkCallable
  def fgk_call(input)
    input
  end
end

module FgkBase
  def self.included(base)
    class << base
      prepend FgkCallable
    end
  end
end

class FgkCreate
  prepend FgkBase
end

FgkCreate.fgk_call(1)
