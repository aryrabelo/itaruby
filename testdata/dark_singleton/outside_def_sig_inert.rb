# Issue #6, FP-C: a sig written above `def FpsAlias.twice` reaches `Fps`
# only through an alias no contract pass resolves. Nothing proves
# sorbet-runtime enforces it there, so it is no contract: the call
# with a String stays silent.
require "sorbet-runtime"

module Fps
  extend T::Sig
end

FpsAlias = Fps

module Fps
  sig { params(x: Integer).returns(Integer) }
  def FpsAlias.twice(x) = x * 2
end

Fps.twice("a")
