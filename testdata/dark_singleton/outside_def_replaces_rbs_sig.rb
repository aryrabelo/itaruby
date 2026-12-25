# Issue #6, FP-C: the `#:` signature describes the body the outside def
# replaced. MRI prints "S".
class Fpg
  #: () -> Fpg
  def self.word = new
end

def Fpg.word = "s"

p Fpg.word.upcase
