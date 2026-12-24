# frozen_string_literal: true

# FP-MODTSIG (2026-12-24): `class Module; include T::Sig` with no
# vendored sorbet-runtime in the project. The declared `T::Sig` stub
# carries no methods, but sorbet-runtime's `T::Sig` defines `sig`, so every
# class and module body may call it. MRI runs this clean.
require "sorbet-runtime"

class Module
  include T::Sig
end

class MtsPlank
  sig { params(x: Integer).void }
  def mts_take(x); end
end

module MtsBox
  sig { returns(Integer) }
  def self.mts_one = 1
end

MtsPlank.new.mts_take(1)
MtsBox.mts_one
