# frozen_string_literal: true

# Issue #6 (FP-H): when the alias's target is not a project module (here
# the core `Process`; in fastlane, `FastlaneCore` when only `fastlane/`
# is checked), the reopening cannot become it. Its class object is
# unknown, never a closed, empty module.
module FhuApp
  Helper = Process

  module Helper
    class FhuDevice
    end
  end

  Helper.pid
end
