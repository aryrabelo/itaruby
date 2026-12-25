# Issue #6, FP-C: `Fpr.scale` carries a sig in its own body, and a later
# `def FprAlias.scale` replaces it through an alias. The body that runs
# takes any argument, so MRI prints "aa" and the sig governs nothing.
require "sorbet-runtime"

module Fpr
  extend T::Sig

  sig { params(x: Integer).returns(Integer) }
  def self.scale(x) = x * 2
end

FprAlias = Fpr

def FprAlias.scale(x) = x * 2

p Fpr.scale("a")
