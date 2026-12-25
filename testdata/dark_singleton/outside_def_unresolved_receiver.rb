# Issue #6, FP-C: inside `module FpuHost`, `Fpu` is a constant holding a
# runtime value, so the receiver resolves to no class. The top-level `Fpu`
# that shares its spelling gets nothing. MRI prints 1 and then raises
# NoMethodError on the last line.
module Fpu
end

module FpuHost
  Fpu = Object.new

  def Fpu.only_inner(a) = a

  p Fpu.only_inner(1)
end

Fpu.only_inner(1)
