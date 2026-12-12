# frozen_string_literal: true

# Review of #25, ORDER side: Ruby orders a link's prepends by load time,
# across the call form and the keyword form. `CcoWide`, prepended LATER
# by the reopening, shadows `CcoNarrow`. The checker cannot prove load
# order across files and forms, so two different literal `cco_size`
# definitions in one tier answer nothing: the two-argument call MRI runs
# clean stays silent instead of being judged against `CcoNarrow`.
module CcoNarrow
  def cco_size(width)
    width
  end
end

module CcoWide
  def cco_size(width, height)
    width * height
  end
end

Module.prepend(CcoNarrow)

class Module
  prepend CcoWide
end

class CcoCrate; end

raise "bad" unless CcoCrate.cco_size(2, 3) == 6
