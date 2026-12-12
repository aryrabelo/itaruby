# Same planted typo as ../narrowing_core_typo.rb, behind a Gemfile: silent
# whichever root is checked. As its own root the Gemfile is discovered
# upward; from a parent root this file sits below a nested gem project
# (`GemScopedFiles`, issue #6 FP-A), so its gems are not known either.
class CoreConclusiveGatedAppender
  def append(x)
    if x.is_a?(String)
      x.pushh(1)
    end
    x
  end
end
