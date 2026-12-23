# Control for FP-I: only the exact name is known. MRI: `undefined method
# 'Pathnam' for class FpiTypo`, and the same for `PathName`.
require "pathname"

class FpiTypo
  def self.path_for(name)
    Pathnam(name)
  end

  def self.root
    PathName("cache")
  end
end
