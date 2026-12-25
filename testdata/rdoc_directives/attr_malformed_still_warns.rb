# Control: a trailing `#:` that is neither a type nor a signature keeps its
# E0105 on an `attr_*` line, and so does a bare type above a `def`, which
# is not a method signature. Three warnings, lines 6, 9 and 12.
class RdocDirAttrMalformed

  attr_reader :x #: Array[
  def one(v) = v

  attr_accessor :y #: the name
  def two(v) = v

  #: Integer
  def three(v) = v
end
