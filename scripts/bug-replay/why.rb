#!/usr/bin/env ruby
# frozen_string_literal: true

# why.rb — why itaruby stayed silent on each planted defect it missed.
#
#   ruby why.rb [--compare]     reads measured/planted.tsv, writes
#                               measured/silence.tsv (or compares with it)
#
# The reason is read from itaruby itself, never guessed: a call to a method
# that exists nowhere (`zzq_probe`) is written next to the missed call, on the
# SAME receiver, and the `--stats` census is taken with and without it. The
# one bucket that moves says what itaruby knew about that receiver; when it
# only says the chain was already dead, the same question goes to the call
# that produced the receiver. An unknown constant in the same place tells
# first whether the checker visits that code at all. For nil_guard the final
# reason is always nil (itaruby has no nilability diagnostic); the bucket is
# still the answer that matters, because a nil check needs a typed receiver.

require_relative 'measure'
require 'prism'

BUCKETS = {
  'receiver unknown: project method with no inferred return' => ['project ret'],
  'receiver unknown: method parameter' => ['method param'],
  'receiver unknown: block parameter' => ['block param'],
  'receiver unknown: core method with no modeled return' => ['core ret'],
  'receiver unknown: chain already dead' => ['dead chain'],
  'receiver unknown: instance variable' => ['ivar'],
  'receiver unknown: unresolved constant' => ['constant'],
  'receiver unknown: other expression' => ['other'],
  'core class kept open (Bundler project)' => ['not ancestry'],
  'gem: unresolved ancestor' => ['unresolved name'],
  'gem: ancestor declared without methods' => ['declared open'],
  'open project class: unmodeled class-body call' => ['project dsl'],
  'open project class: class-body block' => ['project block'],
  'open project class: eval/send/dynamic definition' => ['project meta'],
  'open project class: method_missing or abstract raise' => ['project missing'],
  'open project class: reopens an external class' => ['project other'],
  'receiver closed and known' => ['diagnosed']
}.freeze

def census(root)
  out, = Open3.capture2e(ITA, 'check', '--stats', '.', chdir: root)
  text = out[/^coverage: .*/m] or die('no census in the --stats output')
  counts = {}
  text = text.sub(/^    project ret by cause:.*?(?=^    \S|\z)/m, '')
  text.each_line { |l| (m = l.match(/\A\s+([a-z][a-z ]*?)\s+(\d+)\s+\d+\.\d%/)) && counts[m[1]] = m[2].to_i }
  counts
end

class Calls < Prism::Visitor
  attr_reader :list, :writes

  def initialize
    @list = []
    @writes = []
    super
  end

  def visit_local_variable_write_node(node)
    @writes << node
    super
  end

  def visit_call_node(node)
    @list << node
    super
  end
end

def missed_call(calls, mutant)
  at = mutant['start']
  calls.select do |n|
    case mutant['family']
    when 'method' then n.message_loc&.start_offset == at
    when 'nil_guard' then n.call_operator_loc&.start_offset == at
    when 'constant' then false
    else
      name = mutant['why'][/\A(?:every (?:sig of )?)?(\S+)/, 1]
      n.name.to_s == name && n.location.start_offset <= at && at <= n.location.end_offset
    end
  end.max_by { |n| n.location.start_offset }
end

# Runs the block with `first` evaluated right before the code at start...stop.
def with_probe(file, source, start, stop, first)
  text = source.byteslice(0, start) + "(#{first}; " + source.byteslice(start, stop - start) + ')' + source.byteslice(stop..)
  return unless Prism.parse(text).success?

  File.binwrite(file, text)
  yield
ensure
  File.binwrite(file, source)
end

def bucket(root, file, source, call)
  receiver = call.receiver&.slice
  span = [call.location.start_offset, call.location.end_offset]
  probe = receiver ? "#{receiver}.zzq_probe" : 'zzq_probe()'
  after = with_probe(file, source, *span, probe) { census(root) }
  before = with_probe(file, source, *span, receiver || 'nil') { census(root) }
  return 'unclassified: probe does not parse here' unless after && before

  moved = after.keys.select { |k| after[k] - before.fetch(k, 0) == 1 }
  BUCKETS.find { |_, keys| (keys & moved).any? }&.first || "unclassified: #{moved.join(',')}"
end

DEAD = 'receiver unknown: chain already dead'

# A dead chain names no cause: step to the call that produced the receiver,
# through the last write of a local variable, until the bucket says more.
def producer(call, writes)
  node = call.receiver
  if node.is_a?(Prism::LocalVariableReadNode)
    node = writes.select { |w| w.name == node.name && w.location.start_offset < call.location.start_offset }
                 .max_by { |w| w.location.start_offset }&.value
  end
  node = node.body.body.last if node.is_a?(Prism::ParenthesesNode) && node.body.is_a?(Prism::StatementsNode)
  node if node.is_a?(Prism::CallNode)
end

def reason(root, mutant)
  file = File.join(root, mutant['path'])
  source = File.binread(file).force_encoding('UTF-8')
  calls = Calls.new
  Prism.parse(source).value.accept(calls)
  call = missed_call(calls.list, mutant)
  span = call ? [call.location.start_offset, call.location.end_offset] : [mutant['start'], mutant['stop']]
  visited = if call
              with_probe(file, source, *span, 'ZzqProbe') { ita(root).any? { |d| d.key.include?('`ZzqProbe`') } }
            else
              File.binwrite(file, source.byteslice(0, span[0]) + 'ZzqProbe' + source.byteslice(span[1]..))
              ita(root).any? { |d| d.key.include?('ZzqProbe') }
            end
  File.binwrite(file, source)
  return 'code the checker never visits' unless visited
  return 'constant' unless call

  found = bucket(root, file, source, call)
  8.times do
    break unless found == DEAD && (call = producer(call, calls.writes))

    found = bucket(root, file, source, call)
  end
  found
ensure
  File.binwrite(file, source) if source
end

if $PROGRAM_NAME == __FILE__
  lock!
  mutants = File.readlines(File.join(HERE, 'mutations', 'brew.jsonl')).map { |l| JSON.parse(l) }.to_h { |m| [m['id'], m] }
  missed = File.readlines(File.join(HERE, 'measured', 'planted.tsv'), chomp: true).drop(1).map { |l| l.split("\t") }
               .reject { |r| r[3].start_with?('HIT') }
  # Three copies of the whole checkout, because every probe rewrites a file.
  checkout('brew', pinned('brew'))
  queue = Queue.new
  missed.each { |m| queue << m }
  queue.close
  found = {}
  3.times.map do |n|
    copy = File.join(WORK, "why-#{n}")
    FileUtils.rm_rf(copy)
    FileUtils.cp_r(File.join(WORK, 'brew'), copy)
    Thread.new do
      while (id, = queue.pop)
        found[id] = reason(File.join(copy, ROOTS['brew']), mutants.fetch(id))
        warn "#{id} #{found[id]}"
      end
      FileUtils.rm_rf(copy)
    end
  end.each(&:join)
  table = [%w[mutant family sorbet reason]] + missed.map { |id, family, _, _, sorbet, *| [id, family, sorbet.split.first, found.fetch(id)] }
  text = table.map { |r| "#{r.join("\t")}\n" }.join
  path = File.join(HERE, 'measured', 'silence.tsv')
  unless ARGV.include?('--compare')
    File.write(path, text)
    exit
  end
  same = File.exist?(path) && File.read(path) == text
  puts "silence.tsv: #{same ? 'same as measured/' : 'DIFFERS from measured/'}"
  exit(same ? 0 : 3)
end
