# `uvc_memo` may replace the method; the body it was given still raises
# when called.
module UvcMemo
  def uvc_memo(name) = name
end

class UvcUnknown
  extend UvcMemo

  uvc_memo def uvc_a = 1.uvc_zork
  private uvc_memo def uvc_b = 1.uvc_zork
  uvc_memo private def uvc_c = 1.uvc_zork
end
