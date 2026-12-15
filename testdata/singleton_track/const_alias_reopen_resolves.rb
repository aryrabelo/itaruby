# frozen_string_literal: true

# Issue #6 (FP-H): fastlane writes `Helper = FastlaneCore::Helper` inside
# `module Fastlane` and then reopens `module Helper` there to nest its own
# classes. The reopening IS `FastlaneCore::Helper`, so its module methods
# answer through the alias, and a constant the reopening writes is the
# target's. main (2026-12-12) read the reopening as a new, empty, closed
# module and accused `fh_test?`.
module FhCore
  module Helper
    def self.fh_test?
      false
    end
  end
end

module FhApp
  Helper = FhCore::Helper
end

module FhApp
  module Helper
    FH_LIMIT = 3

    class Device
    end
  end
end

module FhApp
  class Action
    def self.run
      [Helper.fh_test?, Helper::FH_LIMIT, Helper::Device.name]
    end
  end
end

FhApp::Action.run
