# Issue #6: `Fqd.define_singleton_method(:m)` with a literal name defines
# `m` on `Fqd`, alone or over an earlier `def Fqd.m`. The block's arity and
# value are not read. MRI runs the first three calls; each of the others
# raises NoMethodError.
class Fqd
end

def Fqd.word(a) = a.succ
Fqd.define_singleton_method(:word) { "s" }
Fqd.define_singleton_method(:late) { |a| a }
Fqd.define_singleton_method("text") { "t" }

Fqd.word.upcase
Fqd.late(1)
Fqd.text
Fqd.lote
Fqd.new.late(1)
