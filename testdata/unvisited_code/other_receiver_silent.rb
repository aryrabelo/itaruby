# Runs clean on MRI: `def X.m` runs on X, wherever it is written.
class UvcOther
  def self.uvc_only_here = 1
end

module UvcOtherRegistry
  def self.uvc_add(name) = name
end

class UvcWriter
  def UvcOther.uvc_plain = uvc_only_here
  UvcOtherRegistry.uvc_add def UvcOther.uvc_added = uvc_only_here

  private_class_method def self.uvc_hidden = 1
  public_class_method def UvcWriter.uvc_own = uvc_hidden
end
UvcOther.uvc_plain
UvcOther.uvc_added
UvcWriter.uvc_own
