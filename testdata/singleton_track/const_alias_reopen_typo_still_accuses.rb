# frozen_string_literal: true

# Issue #6 (FP-H), CONTROL: the reopening through the alias is the
# target itself, which stays closed. `fh_tset?` is a name the target
# never defines, a certain NoMethodError, so it keeps its E0101.
module FhtCore
  module Helper
    def self.fh_test?
      false
    end
  end
end

module FhtApp
  Helper = FhtCore::Helper

  module Helper
    class Device
    end
  end

  Helper.fh_tset?
end
