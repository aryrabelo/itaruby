# Issue #6: `def Fqi.m` inside a method body runs only when that method is
# called, so the name answers with no arity and no return type, even over a
# def that is already there. The receiver still resolves in the scope where
# it is written. MRI runs everything above the last three lines; each of
# those raises NoMethodError.
class Fqi
end

class FqiHost
  class Fqi
  end

  def self.install
    def Fqi.inner = 1
  end
end

def Fqi.word(a) = a.succ

def fqi_install
  def Fqi.late(a) = a
  def Fqi.word = "s"
end

fqi_install
FqiHost.install
Fqi.late(1)
Fqi.word.upcase
FqiHost::Fqi.inner
Fqi.lote
Fqi.inner
Fqi.new.late(1)
