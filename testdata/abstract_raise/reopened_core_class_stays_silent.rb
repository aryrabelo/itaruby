# Issue #6 FP-K, the same cause on the other header reason: a reopening
# of a core class (`ReopenedExternal`) carrying a `raise
# NotImplementedError` stub used to keep the weaker `AbstractRaise`
# reason, so the reopened `Hash` read as a closed class with no
# superclass and `Hash#fetch` was missing from its subclass.
# Silent: zero diagnostics.
class Hash
  def fpk_abstract_hook
    raise NotImplementedError
  end
end

class FpkSettings < Hash
  def port
    fetch(:port, 80)
  end
end

FpkSettings.new.port
