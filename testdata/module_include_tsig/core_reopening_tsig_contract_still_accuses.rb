# frozen_string_literal: true

# FP-MODTSIG control (2026-12-24, cubic review of #35): silencing the false
# E0101 on `sig` must not silence the contract the `sig` declares. MRI
# raises TypeError on the blamed call.
require "sorbet-runtime"

class Module
  include T::Sig
end

class MtkPlank
  sig { params(x: Integer).void }
  def mtk_take(x); end
end

MtkPlank.new.mtk_take("a")
