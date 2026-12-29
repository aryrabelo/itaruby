# Issue #6 FP-I, brew's shape (`Library/Homebrew/api/packages_index.rb:32`):
# `Kernel#Pathname` is private and installed by `require "pathname"`, a
# default-stdlib extension `gen-core-inventory.rb`'s `--disable-gems`
# harvest never loads before Ruby 4.0, exactly like `URI`. Reached with
# self = a class, and with self = an instance: since the inventory took in
# 4.0 it answers the first alone, and only core.rs's list answers the second.
require "pathname"

class FpiPackagesIndex
  def self.path_for(name)
    Pathname(name)
  end

  def path_of(name)
    Pathname(name)
  end
end

module FpiUtils
  ROOT = Pathname("cache")
end
