# frozen_string_literal: true

# FP-MODTSIG control (2026-12-24): `class Module; include T::Sig` answers
# `sig` on class objects only. A misspelling on a class object and `sig`
# on an INSTANCE (Module's includes are not on an instance's dispatch)
# both raise NoMethodError in MRI and keep their E0101.
require "sorbet-runtime"

class Module
  include T::Sig
end

class MttPlank
  def mtt_one = 1
end

begin
  MttPlank.sigg
rescue NoMethodError
  nil
end
MttPlank.new.sig
