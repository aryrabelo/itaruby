# frozen_string_literal: true

# Loaded with `ruby -r` before every probe so MRI judges the same
# sorbet-runtime the probes' Gemfile.lock names, never whichever version
# happens to be newest on this machine (measured 2026-12-22: without the pin
# MRI loaded 0.6.13036 while the lock said 0.6.13437).
gem "sorbet-runtime", "= 0.6.13437"
