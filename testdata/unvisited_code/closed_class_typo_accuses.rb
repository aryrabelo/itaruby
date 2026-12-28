# The prefix answers for its own def only: the class stays closed.
module UvcTypoRegistry
  def self.uvc_add(name) = name
end

class UvcTypo
  UvcTypoRegistry.uvc_add def uvc_added = 1

  def uvc_go = uvc_addde
end
