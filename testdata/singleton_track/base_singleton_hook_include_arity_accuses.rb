# frozen_string_literal: true

# Issue #6 (FP-G), ACCUSATION side of the `included` spelling: the module
# an `included` hook includes into the includer's class object keeps its
# real signature, so the zero-argument call is an E0102 MRI really raises.
module FgiShared
  def fgi_find(key)
    key
  end
end

module FgiMixed
  def self.included(base)
    class << base
      include FgiShared
    end
  end
end

class FgiUpdate
  include FgiMixed
end

FgiUpdate.fgi_find
