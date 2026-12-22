# Issue #6 FP-K (huginn's `native_json` migration, 20 sites): a class
# whose superclass is a CALL (`ActiveRecord::Migration[7.0]`) has an
# unknowable ancestry, and a `raise NotImplementedError` in one of its
# methods must not make it read as a closed abstract base with no
# superclass. The body is walked before the header, so the stub's
# `AbstractRaise` used to win over `DynamicSuperclass` and every inherited
# call became E0101.
# Silent: zero diagnostics.
class FpkVersionedBase
  def self.[](_version)
    self
  end

  def change_column(*)
    nil
  end
end

class FpkNativeJson < FpkVersionedBase[7.0]
  def up
    change_column(:events, :payload, :json)
  end

  def down
    raise NotImplementedError
  end
end

FpkNativeJson.new.up
