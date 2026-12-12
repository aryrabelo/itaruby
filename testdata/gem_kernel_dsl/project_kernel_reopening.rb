# Issue #6 FP-O: a PROJECT reopening of `Kernel`, `Object` or `BasicObject` defines a
# method every instance answers, so a receiverless call from an instance
# method of an ordinary class resolves. zammad's `lib/core_ext/kernel.rb`
# is this shape (`module Kernel; def __(string)`), with 222 `__('...')`
# calls that read as E0101 before the instance track read the reopening.
module Kernel
  def __(string)
    string
  end
end

class Object
  def fpo_present?
    true
  end
end

class BasicObject
  def fpo_basic?
    true
  end
end

class FpoTranslator
  def label
    __("Close")
  end

  def ready?
    fpo_present?
  end

  def basic?
    fpo_basic?
  end
end

raise "bad" unless FpoTranslator.new.label == "Close"
raise "bad" unless FpoTranslator.new.ready?
raise "bad" unless FpoTranslator.new.basic?
