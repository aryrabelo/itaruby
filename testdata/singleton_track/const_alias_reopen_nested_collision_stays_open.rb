# frozen_string_literal: true

# Issue #6 (FP-H), review of #28: the target and the reopening both nest
# `Device`, one class at runtime filed as two index entries. Neither entry
# holds the other's methods, so both stand down.
module FhxCore
  module Helper
    class Device
      def self.fhx_core; end
    end
  end
end

module FhxApp
  Helper = FhxCore::Helper

  module Helper
    class Device
      def self.fhx_app; end
    end
  end
end

FhxCore::Helper::Device.fhx_app
FhxApp::Helper::Device.fhx_core
