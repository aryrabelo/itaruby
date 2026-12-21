# frozen_string_literal: true

# Issue #6 (FP-H): an alias of a reopened alias names the same module.
# `FhcApp::Helper = FhcMid::Helper`, itself `FhcCore::Helper`, so both
# reopenings are `FhcCore::Helper` whatever order they are read in.
module FhcCore
  module Helper
    def self.fhc_test?
      false
    end
  end
end

module FhcMid
  Helper = FhcCore::Helper

  module Helper
    class Device
    end
  end
end

module FhcApp
  Helper = FhcMid::Helper

  module Helper
    class Gadget
    end
  end

  Helper.fhc_test?
end
