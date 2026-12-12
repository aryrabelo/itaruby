# Control for `dynamic_superclass_stays_silent.rb`: the same abstract
# stub under a CONSTANT superclass keeps a readable chain, so a name no
# member defines is still a real bug. Only a dynamic header opens the
# class.
# BUG: exactly one E0101 at the `change_colum` call (15:5); MRI raises
# NoMethodError there.
class FpkTypoBase
  def change_column(*)
    nil
  end
end

class FpkTypoMigration < FpkTypoBase
  def up
    change_colum(:events, :payload, :json)
  end

  def down
    raise NotImplementedError
  end
end

FpkTypoMigration.new.up
