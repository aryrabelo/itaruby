# frozen_string_literal: true

# FP-MODTSIG (2026-12-24): the CALL form, `Module.include(T::Sig)`, puts
# sorbet-runtime's `sig` on every class object exactly like the reopening
# form. MRI runs this clean.
require "sorbet-runtime"

Module.include(T::Sig)

class MtcPlank
  sig { params(x: Integer).void }
  def mtc_take(x); end
end

MtcPlank.new.mtc_take(1)
