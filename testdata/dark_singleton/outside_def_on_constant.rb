# Issue #6, FP-C: a method defined from outside on a constant receiver
# (redmine's `def Diff.lcs`) lands on that constant's singleton, written
# directly or through a literal alias. MRI runs every call above the last
# line; the last line raises NoMethodError (`lcz` is a typo of `lcs`).
module Fpc
end

def Fpc.lcs(a, b) = a & b

FpcAlias = Fpc
def FpcAlias.via_alias = 1

p Fpc.lcs([1], [1])
p Fpc.via_alias
p Fpc.lcz([1], [1])
