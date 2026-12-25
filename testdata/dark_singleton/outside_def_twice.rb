# Issue #6, FP-C: two outside definitions of one name, with different
# arities. Which one runs depends on load order, so no arity is provable.
# Here the second wins and MRI prints 1.
module Fpd
end

def Fpd.two(a) = a
def Fpd.two(a, b) = a

p Fpd.two(1, 2)
