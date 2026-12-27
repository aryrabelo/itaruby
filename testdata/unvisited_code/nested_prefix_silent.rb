# Runs clean on MRI.
module UvcNestedMemo
  def uvc_memo(name) = name
end

class UvcNested
  extend UvcNestedMemo

  def initialize
    @uvc_name = "a"
  end

  private uvc_memo def uvc_inner = 1

  def uvc_go = uvc_inner
end
UvcNested.new.uvc_go

class UvcAttr
  def initialize
    @uvc_name = "a"
  end

  private attr_reader :uvc_name

  def uvc_go = uvc_name.upcase
end
UvcAttr.new.uvc_go

class UvcFilled
  def initialize
    @uvc_filled = nil
  end

  private def uvc_fill = @uvc_filled = "s"

  def uvc_go
    uvc_fill
    @uvc_filled.upcase
  end
end
UvcFilled.new.uvc_go

module UvcFunctions
  def self.uvc_plain = 1

  module_function def uvc_copied = uvc_plain

  class << self
    def uvc_pub = 2
    private def uvc_priv = uvc_pub + uvc_plain
    def uvc_go = uvc_priv
  end
end
UvcFunctions.uvc_copied
UvcFunctions.uvc_go
