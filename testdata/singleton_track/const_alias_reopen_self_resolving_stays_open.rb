# frozen_string_literal: true

# Issue #6 (FP-H): `FhoHelper = FhoHelper` runs before the reopening, so
# Ruby reads the top-level `FhoHelper`. The index, which sees the
# reopening already filed at `FhoApp::FhoHelper`, resolves the alias to
# that reopening itself: a target it cannot prove, so the reopening
# stands down instead of staying a closed, empty module.
module FhoHelper
  def self.fho_test?
    false
  end
end

module FhoApp
  FhoHelper = FhoHelper

  module FhoHelper
    class Device
    end
  end

  FhoHelper.fho_test?
end
