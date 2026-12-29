#!/usr/bin/env ruby
# frozen_string_literal: true

# Calls to core methods that a real Ruby accepts, for the test
# `every_core_call_ruby_accepts_stays_silent`
# (crates/itaruby_semantic/tests/core_conclusive.rs). Each line of the output
# is `<class of the result><TAB><call>`: the program runs, so any error
# itaruby reports on it is false.
#
# For every public method of a few core literals, this writes calls with 0 to
# 3 arguments, runs each one, and keeps those that do not raise. One file
# holds the union of every supported Ruby, because itaruby does not know
# which one a project runs:
#
#   once per supported Ruby (3.3, 3.4, 4.0), on whatever machine has it:
#     ruby scripts/gen-core-calls.rb > calls-<version>.txt
#   sort -u calls-*.txt > crates/itaruby_semantic/tests/core_calls.txt
require "timeout"
# The standard library's extensions of core classes are calls Ruby accepts too.
%w[json yaml bigdecimal/util shellwords pp].each { |lib| require lib }

RECEIVERS = [
  ["7", "-12"], ["2.567", "-1.5"], ['"  Ab-ab\n"', '"3.7kg"'], [":abc"], ["[3, 1, 2]", '["b", "a"]', "[[1, 2], [3, 4]]"],
  ["{ a: 1, b: 2 }", '{ "x" => [1] }'], ["nil"], ["true"]
].freeze
ARGS = [
  "1", "2", "0", "-1", '"a"', '"-"', '"\n"', "/a/", ":a", ":ascii", ":b", "nil", "true", "1.5", "[1]", "[2, 9]", "{ c: 3 }", "1..2",
  "Integer", "half: :even", "random: Random.new(1)", "chomp: true"
].freeze
BLOCKS = ["", " { |x| x }", " { |x, y| [x, y] }", " { true }"].freeze
RESULTS = [Integer, Float, String, Symbol, Array, Hash, NilClass, TrueClass, FalseClass].freeze
IDENTIFIER = /\A[a-z_]\w*[?!]?\z/i
OPERATOR = %r{\A(?:[-+*/%]|\*\*|<=>|==|===|!=|<|<=|>|>=|<<|=~|&|\|)\z}

# Methods that act outside the call: on the process, the terminal, the object
# space, or for as long as they like.
SKIPPED = %i[
  exit exit! abort fork exec system spawn sleep gets readline readlines binding instance_eval instance_exec send __send__ public_send
  then yield_self tap loop trap at_exit syscall select test open eval require require_relative load autoload freeze taint untaint
  pp p puts print putc printf display method singleton_method public_method define_singleton_method instance_variable_set
  remove_instance_variable extend raise fail throw catch callcc srand rand warn caller caller_locations set_trace_func trace_var
  untrace_var proc lambda object_id __id__ hash inspect cycle permutation combination repeated_permutation repeated_combination product
  step upto downto times each_entry lazy to_enum enum_for encode encode! force_encoding unpack unpack1 crypt
].freeze

def spell(receiver, name, args, block)
  if name.match?(IDENTIFIER)
    "#{receiver}.#{name}#{"(#{args.join(", ")})" unless args.empty?}#{block}"
  elsif name == "[]" && block.empty? && args.any?
    "#{receiver}[#{args.join(", ")}]"
  elsif name.match?(OPERATOR) && args.size == 1 && block.empty? && !args[0].match?(/\A\w+: /)
    "#{receiver} #{name} #{args[0]}"
  end
end

def argument_lists
  pairs = ARGS.first(16).product(ARGS).sample(60, random: Random.new(7))
  [[]] + ARGS.map { |a| [a] } + pairs + [["1", "2", "3"], [":a", ":b", ":c"]]
end

$VERBOSE = nil
calls = RECEIVERS.flat_map do |receivers|
  methods = eval(receivers.first).public_methods.uniq - SKIPPED
  methods.product(receivers).flat_map do |method, receiver|
    kept = Hash.new(0)
    argument_lists.product(BLOCKS).filter_map do |args, block|
      shape = [args.size, block.empty?]
      # Four accepted calls of one shape prove as much as forty.
      next if kept[shape] >= 4

      call = spell(receiver, method.to_s, args, block) or next
      result = begin
        Timeout.timeout(1) { eval(call) }
      rescue Exception # rubocop:disable Lint/RescueException
        next
      end
      kept[shape] += 1
      "#{RESULTS.include?(result.class) ? result.class : "-"}\t#{call}"
    end
  end
end
puts calls.uniq
