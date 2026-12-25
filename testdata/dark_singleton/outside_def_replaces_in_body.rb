# Issue #6, FP-C: `Fpb.pair` and `Fpb.word` are defined in the class body
# and replaced by a later outside def with another arity and another return
# type. MRI runs both calls; only the last line raises NoMethodError.
class Fpb
  def self.pair(a) = a

  def self.word = new
end

def Fpb.pair(a, b) = [a, b]

def Fpb.word = "s"

Fpb.pair(1, 2)
Fpb.word.upcase
Fpb.trio(1)
