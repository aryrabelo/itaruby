# Runs clean on MRI: a value under ||=/&&= may or may not run, and a
# receiver, an argument and an `op=` value always do.
class UvcIndexLocals
  def uvc_or_ran
    h = {}
    a = nil
    h[:k] ||= (a = "s")
    a.upcase
  end

  def uvc_or_skipped
    h = { k: 1 }
    a = "s"
    h[:k] ||= (a = 1)
    a.upcase
  end

  def uvc_and_skipped
    h = {}
    a = "s"
    h[:k] &&= (a = 1)
    a.upcase
  end

  def uvc_only_in_the_value
    h = { k: 1 }
    h[:k] ||= (a = 1)
    a.to_a
  end

  def uvc_argument
    h = {}
    i = nil
    h[i = "z"] ||= 1
    i.upcase
  end

  def uvc_receiver
    o = nil
    (o ||= {})[:k] ||= 2
    o.fetch(:k)
  end

  def uvc_op
    h = { n: 0 }
    c = 1
    h[:n] += (c = "q"; 1)
    c.upcase
  end
end
UvcIndexLocals.instance_methods(false).each { |m| UvcIndexLocals.new.send(m) }
