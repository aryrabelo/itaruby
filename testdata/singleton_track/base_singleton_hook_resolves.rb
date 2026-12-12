# frozen_string_literal: true

# Issue #6 (FP-G): spree's `Spree::ServiceModule::Base` puts `Callable` on
# its prepender's class object from its `prepended` hook, through
# `class << base`; `Spree::*.call` was ~100 false E0101s. The `included`
# spelling does the same for an includer. Both calls run clean.
module FpgService
  module Callable
    def fpg_call(*args)
      new.fpg_call(*args)
    end
  end

  module Shared
    def fpg_shared
      :shared
    end
  end

  module Base
    def self.prepended(base)
      class << base
        prepend Callable
      end
    end

    def fpg_call(input)
      input
    end
  end

  module Mixed
    def self.included(base)
      class << base
        include Shared
      end
    end
  end
end

class FpgCreate
  prepend FpgService::Base
end

class FpgUpdate
  include FpgService::Mixed
end

p FpgCreate.fpg_call(1)
p FpgUpdate.fpg_shared
