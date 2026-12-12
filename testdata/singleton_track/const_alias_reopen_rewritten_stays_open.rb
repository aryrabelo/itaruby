# frozen_string_literal: true

# Issue #6 (FP-H): a name written twice names its last write at runtime,
# while the alias table keeps the first. An alias that is not provably
# written once proves no target, so its reopening stands down.
module FhrA
  module Helper
    def self.fhr_a; end
  end
end

module FhrB
  module Helper
    def self.fhr_b; end
  end
end

module FhrApp
  Helper = FhrA::Helper
  Helper = FhrB::Helper

  module Helper
    class Device
    end
  end

  Helper.fhr_b
end
