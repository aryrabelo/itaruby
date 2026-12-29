# Issue #6 FP-I, brew's shape (`Library/Homebrew/api/packages_index.rb:32`):
# `Kernel#Pathname` is private, installed by `require "pathname"` before
# Ruby 4.0 and core since. Reached with self = a class, the generated
# inventory answers; with self = an instance, core.rs's `Object` table does.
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
