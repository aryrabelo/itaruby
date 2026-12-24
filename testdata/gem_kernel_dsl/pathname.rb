# Issue #6 FP-I, brew's shape (`Library/Homebrew/api/packages_index.rb:32`):
# `Kernel#Pathname` is private and installed by `require "pathname"`, a
# default-stdlib extension `gen-core-inventory.rb`'s `--disable-gems`
# harvest never loads, exactly like `URI`. Reached with self = a class.
require "pathname"

class FpiPackagesIndex
  def self.path_for(name)
    Pathname(name)
  end
end

module FpiUtils
  ROOT = Pathname("cache")
end
