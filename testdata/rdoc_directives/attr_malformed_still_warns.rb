# Control: a trailing `#:` that is neither a type nor a signature keeps its
# E0105 on an `attr_*` line, and so does a bare type above a `def`, which
# is not a method signature. Four warnings, lines 6, 9, 12 and 15.
class RdocDirAttrMalformed

  attr_reader :x #: Array[
  def one(v) = v

  attr_accessor :y #: the name
  def two(v) = v

  attr_reader :z #: Array[Process::]
  def three(v) = v

  #: Integer
  def four(v) = v
end
