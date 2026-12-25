# Issue #6, FP-C: `def Fpl.only_inner` written inside `module FplHost`
# defines on `FplHost::Fpl`, the constant `Fpl` names in that scope, and
# never on the top-level `Fpl` that shares its spelling. MRI prints 1 and
# then raises NoMethodError on the last line.
module FplHost
  module Fpl
  end
end

module Fpl
end

module FplHost
  def Fpl.only_inner(a) = a
end

p FplHost::Fpl.only_inner(1)
Fpl.only_inner(1)
