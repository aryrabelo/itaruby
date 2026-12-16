# frozen_string_literal: true

# Issue #6 (FP-G), CONTROL: the hook puts `FgtCallable` on the class
# object and nothing else. `fgt_cal` is a misspelling of its one method, a
# certain NoMethodError, so the class-object track keeps concluding on it.
module FgtCallable
  def fgt_call(input)
    input
  end
end

module FgtBase
  def self.prepended(base)
    class << base
      prepend FgtCallable
    end
  end
end

class FgtCreate
  prepend FgtBase
end

FgtCreate.fgt_cal(1)
