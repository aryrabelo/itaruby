# frozen_string_literal: true

# Issue #6 (FP-H): a reopening that writes its own surface adds it to the
# target at runtime, which the target's index entry does not hold, so the
# reopening's class object stands down instead of becoming the target.
# One reopening per kind of surface: a method, an opening call, a
# singleton prepend. Each `*_target` is the target's, each other name
# the reopening's. The target stands down too (review of #28): read
# through the target's own name, the reopening's surface is still there.
module FhsCore
  module Method
    def self.fhs_method_target; end
  end

  module Opened
    def self.fhs_opened_target; end
  end

  module Prepended
    def self.fhs_prepended_target; end
  end
end

module FhsPrepend
  def fhs_prepended; end
end

module FhsApp
  Method = FhsCore::Method
  Opened = FhsCore::Opened
  Prepended = FhsCore::Prepended

  module Method
    FHS_LIMIT = 1
    def self.fhs_method; end
  end

  module Opened
    define_singleton_method(%i[fhs_opened].first) {}
  end

  module Prepended
    class << self
      prepend FhsPrepend
    end
  end

  Method.fhs_method_target
  Method.fhs_method
  Opened.fhs_opened_target
  Opened.fhs_opened
  Prepended.fhs_prepended_target
  Prepended.fhs_prepended
end

FhsCore::Method.fhs_method
FhsCore::Opened.fhs_opened
FhsCore::Prepended.fhs_prepended
FhsCore::Method::FHS_LIMIT
