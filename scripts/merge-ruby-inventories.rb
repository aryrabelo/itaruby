#!/usr/bin/env ruby
# Union of one inventory harvested from several Ruby versions. itaruby does
# not know which Ruby a project runs, so a method any supported version
# defines exists: `Array#rfind` is 4.0 only, and `String#to_d` left the
# standard library in 3.4, when `bigdecimal` became a bundled gem. An
# inventory from ONE Ruby turns the other versions' methods into false
# E0101s.
#
#   once per supported Ruby (3.3, 3.4, 4.0), on whatever machine has it:
#     ruby --disable-gems scripts/gen-core-inventory.rb > core-<version>.txt
#     ruby --disable-gems scripts/gen-stdlib-core-ext.rb > ext-<version>.txt
#   ruby scripts/merge-ruby-inventories.rb core-*.txt > \
#     crates/itaruby_semantic/declarations/core_inventory.txt
#   ruby scripts/merge-ruby-inventories.rb ext-*.txt > \
#     crates/itaruby_semantic/declarations/stdlib_core_ext.txt
#
# The newest file gives the comments and the layout. Every other file only
# adds lines, each inside its own block (`Array#`, `Kernel~`, `@Digest`, `::`).
GENERATED = /\A# Generated with Ruby (\d+\.\d+\.\d+) /

# A version left out takes its methods out of the union, silently.
SUPPORTED = %w[3.3 3.4 4.0].freeze

files = ARGV.map do |path|
  lines = File.readlines(path, chomp: true)
  version = lines.filter_map { |l| l[GENERATED, 1] }.first or abort("#{path}: no `Generated with Ruby` line")
  [Gem::Version.new(version), lines]
end.sort_by(&:first)
missing = SUPPORTED - files.map { |version, _| version.segments.first(2).join(".") }
abort("no harvest from Ruby #{missing.join(", ")}") if missing.any?

block = ->(line) { line[/\A(?:::|@|[A-Za-z]+[#~])/] }
base = files.last[1]
extra = (files.flat_map { |_, lines| lines.select(&block) }.uniq - base).group_by(&block)

base.chunk_while { |a, b| block[a] && block[a] == block[b] }.each do |chunk|
  if (key = block[chunk.first])
    puts((chunk + extra.fetch(key, [])).sort)
    extra.delete(key)
  elsif chunk.first.match?(GENERATED)
    puts "# Union of Ruby #{files.map(&:first).join(", ")}."
  else
    puts chunk
  end
end
# A block the newest Ruby has no line for.
puts extra.values.flatten.sort
