# Control for issue #6 FP-O: the project `Kernel` reopening answers only
# the names it literally defines. Its computed `define_method` makes the
# reopening unreadable, and that must not silence every instance lookup
# (the `Kernel` link is shared by every receiver): `fpo_absent` is defined
# nowhere and MRI raises NoMethodError on line 22.
module Kernel
  def __(string)
    string
  end

  %w[fpo_computed].each do |n|
    define_method(n) { :computed }
  end
end

class FpoLabeler
  def label
    __("Close")
  end

  def broken
    fpo_absent("Close")
  end
end

raise "bad" unless FpoLabeler.new.label == "Close"
FpoLabeler.new.broken
