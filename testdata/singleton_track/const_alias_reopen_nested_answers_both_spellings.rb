# frozen_string_literal: true

# Issue #6 (FP-H), review of #28: a class the reopening nests is the
# target's at runtime, so it answers to the target's spelling as well and
# stays closed under both. `fhn_mkae` is a certain NoMethodError.
module FhnCore
  module Helper
    def self.fhn_test?
      false
    end
  end
end

module FhnApp
  Helper = FhnCore::Helper

  module Helper
    class Device
      def self.fhn_make; end
    end
  end
end

FhnApp::Helper::Device.fhn_make
FhnCore::Helper::Device.fhn_make
FhnCore::Helper::Device.fhn_mkae
