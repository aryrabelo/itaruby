# frozen_string_literal: true

# Issue #6 (FP-G), ACCUSATION side: the mixin a `prepended` hook puts on
# the prepender's class object keeps its real signature, so the zero-
# argument call is an E0102 MRI really raises.
module FgaCallable
  def fga_call(input)
    new.fga_run(input)
  end
end

module FgaBase
  def self.prepended(base)
    class << base
      prepend FgaCallable
    end
  end

  def fga_run(input)
    input
  end
end

class FgaCreate
  prepend FgaBase
end

FgaCreate.fga_call
