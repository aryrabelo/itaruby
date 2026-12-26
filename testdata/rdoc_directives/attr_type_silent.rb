# RBS inline types an attribute in a trailing comment (github.com/ruby/rbs,
# docs/inline.md, "Type annotations for attributes"). It is the attribute's
# type, never a signature of the `def` on the next line. MRI runs this
# clean. Sorbet 0.6.13437 rejects the form: it reads it as
# `T.let(attr_reader(:x), Integer)`.
class RdocDirAttr
  attr_reader :x #: Integer
  def one(v) = v

  attr_writer :y #: String?
  def two(v) = v

  attr_accessor :a, :b #: Array[String]
  def three(v) = v

  private attr_reader :c #: Integer | nil
  def four(v) = v

  attr_reader :d,
              :e #: Hash[Symbol, Integer]
  def five(v) = v

  attr_reader :f #: ::Integer | Array[::Process::Status]
  def six(v) = v

  attr_reader :g #: 1 | 2
  def seven(v) = v
end

attr = RdocDirAttr.new
attr.a = 1
attr.one(1)
