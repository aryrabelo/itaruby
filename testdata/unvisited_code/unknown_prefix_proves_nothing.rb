# Runs clean on MRI: the prefix replaced each method, so neither the
# written arity nor the written signature binds a caller or the body.
class UvcReplaced
  def self.uvc_swap(name)
    define_method(name) { |*args| args.size.to_s }
    name
  end

  uvc_swap def uvc_two(n) = n
  uvc_swap def uvc_text = 1

  def uvc_go = [uvc_two(1, 2).upcase, uvc_text.upcase]
end
UvcReplaced.new.uvc_go

module UvcRegistry
  def self.uvc_add(name) = name

  def self.uvc_swap(host, name)
    host.define_method(name) { |*args| args.size.to_s }
  end
end

# Nothing in these classes' own bodies opens them.
class UvcAdded
  UvcRegistry.uvc_add def uvc_added = 1

  def uvc_go = uvc_added
end
UvcAdded.new.uvc_go

class UvcFar
  UvcRegistry.uvc_swap self, def uvc_far(n) = n

  def uvc_go = uvc_far(1, 2)
end
UvcFar.new.uvc_go

# The first body lives on as `uvc_loud`; the later def's signature is not
# its own.
class UvcKeptBody
  def self.uvc_keep(as, name)
    body = instance_method(name)
    define_method(as) { |*args| body.bind_call(self, *args) }
  end

  uvc_keep :uvc_loud, def uvc_signed(n) = n.upcase

  #: (Integer) -> Integer
  def uvc_signed(n) = n
end
UvcKeptBody.new.uvc_loud("a")

class UvcReplacedSignature
  #: (Integer) -> Integer
  UvcRegistry.uvc_swap self, def uvc_typed(n) = n

  def uvc_go = uvc_typed(1).upcase
end
UvcReplacedSignature.new.uvc_go

class UvcReplacedSingleton
  UvcRegistry.uvc_swap singleton_class, def UvcReplacedSingleton.uvc_out(n) = n
end
UvcReplacedSingleton.uvc_out(1, 2)
