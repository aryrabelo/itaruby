# Every body below raises NoMethodError on MRI: the def runs whatever
# macro it is passed to, on the self and track it has without the prefix.
class UvcVisibility
  def self.uvc_make = 1

  private def uvc_inst = uvc_make
  public def uvc_pub = 1.uvc_zork
  protected def uvc_prot = 1.uvc_zork

  private_class_method def self.uvc_cls
    uvc_inst
  end

  class << self
    private def uvc_sclass = uvc_inst
  end
end
