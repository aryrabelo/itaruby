# `#: () -> RdocDirAttrOther` at the end of an `attr_reader` line never
# types the `def` below it. MRI prints "S".
class RdocDirAttrOther
end

class RdocDirAttrMethodForm
  attr_reader :x #: () -> RdocDirAttrOther
  def word = "s"
end

p RdocDirAttrMethodForm.new.word.upcase
