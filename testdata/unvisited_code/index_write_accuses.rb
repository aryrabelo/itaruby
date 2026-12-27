# Each method raises on MRI.
class UvcIndexWrite
  def uvc_or
    h = {}
    h[:a] ||= 1.uvc_zork
  end

  def uvc_and
    h = { a: 1 }
    h[:a] &&= 1.uvc_zork
  end

  def uvc_op
    h = { a: 1 }
    h[:a] += 1.uvc_zork
  end

  def uvc_receiver
    1.uvc_zork[:a] ||= 1
  end

  def uvc_argument
    h = {}
    h[1.uvc_zork] ||= 1
  end
end
