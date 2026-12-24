# frozen_string_literal: true

# FP-MODTSIG (2026-12-24, cubic review of #35): a project that reopens
# `T::Sig` while loading sorbet-runtime as a gem still has the runtime's
# `sig`, so the `sig` answer must not depend on `T::Sig` being the
# untouched declared stub. MRI runs this clean.
require "sorbet-runtime"

module T::Sig
  def mtr_helper = 1
end

class Module
  include T::Sig
end

class MtrPlank
  sig { params(x: Integer).void }
  def mtr_take(x); end
end

MtrPlank.new.mtr_take(1)
