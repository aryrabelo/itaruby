# Issue #6: nothing proves a `def Fqb.m` inside a block runs, so it answers
# like one in a method body: its name only. MRI runs
# the first two calls; each of the others raises NoMethodError.
class Fqb
  def self.word(a) = a.succ
end

[1].each do
  def Fqb.late(a) = a
  def Fqb.word = "s"
end

Fqb.late(1)
Fqb.word.upcase
Fqb.lote
Fqb.new.late(1)
