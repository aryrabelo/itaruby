#!/usr/bin/env ruby
# frozen_string_literal: true

# mutate.rb — planted defects: one edit per mutant, in real files of a pinned
# tree, at points drawn with a recorded seed before any checker runs.
#
#   ruby mutate.rb draw ROOT [--per-family N] [--seed N] [--skip DIR,DIR]
#                                               JSONL of mutants on stdout
#   ruby mutate.rb draw ROOT --all              every candidate point, no draw
#   ruby mutate.rb core-table                   prove CORE_LITERALS on this Ruby
#
# ROOT is the checked directory (brew: Library/Homebrew). Needs Ruby >= 3.4
# (Prism) and the pstore gem, which Ruby 4 no longer bundles as a default gem.
# Candidates are sorted, shuffled per family, and at most one is taken per file
# and family.
#
# The draw is NOT a function of the tree, the seed and N alone. OUTSIDE is read
# from the classes loaded in this process and the points from the Prism in use,
# so another Ruby or another prism gem draws another sample from the same seed.
# That is why a sample is drawn once, kept in mutations/ with the versions that
# drew it (samples.tsv), and never drawn again to measure.
#
# A mutant counts only if running its line raises in Ruby. Every family
# carries the rule that makes it so, and whatever the rule cannot prove is no
# candidate:
#
#   method        a called method is renamed to a word found nowhere in the
#                 tree (NoMethodError/NameError)
#   constant      the last segment of a constant is renamed the same way
#                 (NameError)
#   arg_drop      the last positional argument is removed; EVERY definition
#                 of that name in the tree requires it, and the name is in no
#                 core/stdlib class nor vendored gem (ArgumentError)
#   arg_extra     one positional argument too many, same condition
#                 (ArgumentError)
#   literal_core  a String literal becomes 42 where the core method raises
#                 TypeError whatever its receiver (CORE_LITERALS, proved by
#                 `core-table`)
#   literal_sig   a literal of the wrong class for a parameter EVERY
#                 definition of that name declares in its `sig`: TypeError
#                 from sorbet-runtime, which brew enables for developers and
#                 for its tests (HOMEBREW_SORBET_RUNTIME)
#   nil_guard     `x&.m` becomes `x.m`, where nil has no `m`: the author's
#                 own guard says x can be nil (NoMethodError)
#
# Never a candidate: a point inside `sig`/`T.type_alias`/`defined?`, inside a
# `begin`/`def` body with a rescue that catches the error, or in test/,
# vendor/ and sorbet/. What remains doubtful is excluded by hand in
# mutations/<id>-excluded.tsv, also before any checker runs.

require 'json'

def option(name) = (i = ARGV.index(name)) && ARGV.fetch(i + 1)

SEED = Integer(option('--seed') || 20_261_226)
SKIP_DIRS = [*%w[test vendor sorbet], *option('--skip')&.split(',')].freeze
FAMILIES = %w[method constant arg_drop arg_extra literal_core literal_sig nil_guard].freeze

# name => [argument index, receiver constant or nil (any), sample]
CORE_LITERALS = {
  'start_with?' => [0, nil, ['"a".start_with?(42)', ':a.start_with?(42)']],
  'end_with?' => [0, nil, ['"a".end_with?(42)', ':a.end_with?(42)']],
  'delete_prefix' => [0, nil, ['"a".delete_prefix(42)']],
  'delete_suffix' => [0, nil, ['"a".delete_suffix(42)']],
  'sub' => [0, nil, ['"a".sub(42, "b")', 'Pathname("a").sub(42, "b")']],
  'gsub' => [0, nil, ['"a".gsub(42, "b")']],
  'split' => [0, nil, ['"a".split(42)']],
  'tr' => [0, nil, ['"a".tr(42, "b")']],
  'match?' => [0, nil, ['"a".match?(42)', '/a/.match?(42)', ':a.match?(42)']],
  'join' => [0, nil, ['["a", "b"].join(42)', 'Pathname("a").join(42)', 'File.join(42)']],
  '/' => [0, nil, ['Pathname("a")/42']],
  '+' => [0, nil, ['"a" + 42', 'Pathname("a") + 42']],
  'fetch' => [0, 'ENV', ['ENV.fetch(42)']],
  '[]' => [0, 'ENV', ['ENV[42]']],
  'exist?' => [0, 'File', ['File.exist?(42)']],
  'new' => [0, 'Pathname', ['Pathname.new(42)']]
}.freeze

if ARGV[0] == 'core-table'
  require 'pathname'
  bad = CORE_LITERALS.values.flat_map(&:last).reject do |code|
    eval(code) # fixed strings above
    false
  rescue TypeError
    true
  end
  puts bad.empty? ? 'core-table: every row raises TypeError' : "no TypeError: #{bad.join(' | ')}"
  exit(bad.empty? ? 0 : 1)
end

abort 'usage: mutate.rb draw ROOT [--per-family N | --all] [--seed N] [--skip DIRS] | core-table' unless ARGV[0] == 'draw' && ARGV[1]
require 'prism'
root = File.expand_path(ARGV[1])
per_family = Integer(option('--per-family') || 30)
every_point = ARGV.include?('--all')

files = Dir.glob('**/*.rb', base: root).sort
own, other = files.partition { |f| (f.split('/')[0..-2] & SKIP_DIRS).empty? }
abort "mutate: no Ruby files under #{root}" if own.empty?
warn "mutate: ruby #{RUBY_VERSION}, prism #{Prism::VERSION}, seed #{SEED}"
SOURCES = own.to_h { |f| [f, File.binread(File.join(root, f)).force_encoding('UTF-8')] }
WORDS = files.flat_map { |f| File.binread(File.join(root, f)).scan(/\w+/n) }.to_h { |w| [w, true] }

# --- what the tree defines ----------------------------------------------------
Sig = Struct.new(:params, :checked)
Definition = Struct.new(:required, :optional, :open, :keywords, :names, :types)

# Collects definitions with the sig above each, and names that some other
# mechanism defines (attr_*, delegate, alias, define_method, T::Struct props).
class DefinitionIndex < Prism::Visitor
  attr_reader :defs, :opaque, :on_nil

  def initialize
    @defs = Hash.new { |h, k| h[k] = [] }
    @opaque = {}
    @on_nil = {}
    super
  end

  # Reopenings that nil answers through.
  NIL_CHAIN = %w[NilClass Object Kernel BasicObject].freeze

  def visit_class_node(node)
    nil_methods(node)
    super
  end

  def visit_module_node(node)
    nil_methods(node)
    super
  end

  def visit_statements_node(node)
    sig = nil
    node.body.each do |child|
      target = child
      target = child.arguments.arguments.first if wraps_def?(child)
      if target.is_a?(Prism::DefNode)
        add(target, sig)
        sig = nil
      else
        sig = read_sig(child)
      end
    end
    super
  end

  def visit_def_node(node)
    add(node, nil) unless @seen&.key?(node.node_id)
    super
  end

  def visit_alias_method_node(node)
    @opaque[node.new_name.unescaped] = true if node.new_name.is_a?(Prism::SymbolNode)
    super
  end

  DEFINERS = %i[attr_reader attr_writer attr_accessor delegate def_delegators def_delegator
                alias_method define_method const prop].freeze
  def visit_call_node(node)
    if DEFINERS.include?(node.name)
      node.arguments&.arguments.to_a.each { |a| symbols(a) { |s| @opaque[s] = true } }
    end
    super
  end

  private

  def nil_methods(node)
    return unless NIL_CHAIN.include?(node.constant_path.slice.delete_prefix('::')) && node.body.is_a?(Prism::StatementsNode)

    node.body.body.each { |n| @on_nil[n.name.to_s] = true if n.is_a?(Prism::DefNode) }
  end

  def symbols(node, &block)
    yield node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    node.compact_child_nodes.each { |c| symbols(c, &block) }
  end

  def wraps_def?(node)
    node.is_a?(Prism::CallNode) && node.receiver.nil? && node.arguments&.arguments&.size == 1 &&
      node.arguments.arguments.first.is_a?(Prism::DefNode)
  end

  def add(node, sig)
    (@seen ||= {})[node.node_id] = true
    params = node.parameters
    unless params
      @defs[node.name.to_s] << Definition.new(0, 0, false, false, [], sig&.params)
      return
    end
    open = params.rest || params.posts.any? || params.keyword_rest.is_a?(Prism::ForwardingParameterNode) ||
           params.requireds.any? { |r| !r.is_a?(Prism::RequiredParameterNode) }
    keywords = params.keywords.any? || !params.keyword_rest.nil?
    names = (params.requireds + params.optionals).map { |r| r.respond_to?(:name) ? r.name.to_s : '' }
    types = sig&.checked ? sig.params : nil
    @defs[node.name.to_s] << Definition.new(params.requireds.size, params.optionals.size, open ? true : false,
                                            keywords, names, types)
  end

  # `sig { ...params(a: X)... }` -> {"a" => "X"}; WithoutRuntime,
  # `.checked(:never)` and `.checked(:tests)` sigs are not always enforced, so
  # they type nothing here.
  def read_sig(node)
    return unless node.is_a?(Prism::CallNode) && node.name == :sig && node.block.is_a?(Prism::BlockNode)
    return Sig.new(nil, false) if node.receiver || node.block.slice.match?(/\.checked\(:(never|tests)\)/)

    params = {}
    call = node.block.body&.body&.first
    while call.is_a?(Prism::CallNode)
      if call.name == :params
        call.arguments&.arguments.to_a.grep(Prism::KeywordHashNode).each do |h|
          h.elements.grep(Prism::AssocNode).each { |e| params[e.key.unescaped] = e.value.slice if e.key.is_a?(Prism::SymbolNode) }
        end
      end
      call = call.receiver
    end
    Sig.new(params, true)
  end
end

INDEX = DefinitionIndex.new
SOURCES.each_value { |src| Prism.parse(src).value.accept(INDEX) }

# Names some class outside the tree also answers: arity proves nothing there.
%w[set json uri fileutils time date tempfile open3 digest erb delegate forwardable optparse socket
   shellwords tsort pstore yaml zlib].each { |lib| require lib }
OUTSIDE = {}
ObjectSpace.each_object(Module) do |m|
  (m.instance_methods(false) + m.private_instance_methods(false) + m.singleton_methods(false)).each do |n|
    OUTSIDE[n.to_s] = true
  end
end
other.each do |f|
  next if f.start_with?('test/', 'sorbet/')

  File.binread(File.join(root, f)).scan(/\bdef\s+(?:self\.)?([a-z_]\w*[?!=]?)/n) { |(n)| OUTSIDE[n] = true }
end
NIL_ANSWERS = (nil.methods + nil.private_methods).to_h { |n| [n.to_s, true] }
%w[blank? present? presence].each { |n| NIL_ANSWERS[n] = true }

def uniform(name)
  defs = INDEX.defs.fetch(name, nil)
  return if defs.nil? || INDEX.opaque[name] || OUTSIDE[name] || defs.any?(&:open)

  defs if defs.map { |d| [d.required, d.optional, d.keywords] }.uniq.size == 1
end

def doubled(name)
  fresh = name.sub(/([a-zA-Z0-9])([?!]?)\z/, '\1\1\2')
  fresh unless fresh == name || WORDS[fresh.delete('?!')]
end

# --- candidates ---------------------------------------------------------------
class Points < Prism::Visitor
  attr_reader :found

  def initialize(path, src)
    @path = path
    @src = src
    @found = []
    @muted = 0
    super()
  end

  CATCHES = %w[StandardError Exception NameError NoMethodError ArgumentError TypeError].freeze

  def muted
    @muted += 1
    yield
  ensure
    @muted -= 1
  end

  def visit_begin_node(node)
    clause = node.rescue_clause
    catching = false
    while clause
      catching ||= clause.exceptions.empty? || clause.exceptions.any? { |e| CATCHES.include?(e.slice.delete_prefix('::')) }
      clause = clause.subsequent
    end
    if catching && node.statements
      muted { node.statements.accept(self) }
      [node.rescue_clause, node.else_clause, node.ensure_clause].compact.each { |c| c.accept(self) }
    else
      super
    end
  end

  def visit_rescue_modifier_node(node) = muted { super }
  def visit_defined_node(_node) = nil

  def visit_class_node(node)
    node.superclass&.accept(self)
    node.body&.accept(self)
  end

  def visit_module_node(node) = node.body&.accept(self)

  def visit_rescue_node(node)
    node.statements&.accept(self)
    node.subsequent&.accept(self)
  end

  def visit_constant_read_node(node) = constant(node, node.name.to_s, node.location)

  def visit_constant_path_node(node)
    return if node.slice.start_with?('T::', '::T::')

    constant(node, node.name.to_s, node.name_loc)
  end

  def constant(node, name, loc)
    return if name == 'T' || !(fresh = doubled(name))

    add('constant', node, loc, fresh, "no constant #{fresh} exists: NameError")
  end

  def visit_call_node(node)
    return if node.name == :sig || (node.receiver&.slice == 'T' && node.name == :type_alias)
    return if node.receiver.is_a?(Prism::ConstantPathNode) && node.receiver.slice.start_with?('T::Sig')

    name = node.name.to_s
    unless node.receiver&.slice == 'T'
      method_name(node, name)
      arity(node, name)
      literals(node, name)
      nil_guard(node, name)
    end
    node.receiver&.accept(self) unless node.receiver&.slice == 'T'
    node.arguments&.accept(self)
    node.block&.accept(self)
  end

  def method_name(node, name)
    return if node.safe_navigation? || node.message_loc.nil? || node.message != name
    return unless name.match?(/\A[a-z_]\w*[?!]?\z/) && (fresh = doubled(name))
    return if node.receiver.nil? && node.variable_call?

    add('method', node, node.message_loc, fresh, "no method #{fresh} exists: NoMethodError")
  end

  # Positional arguments when the call shows all of them, else nil.
  def positionals(node)
    return if node.block.is_a?(Prism::BlockArgumentNode) && node.block.expression.nil?

    args = node.arguments&.arguments.to_a
    return if args.any? { |a| a.is_a?(Prism::SplatNode) || a.is_a?(Prism::ForwardingArgumentsNode) }

    hash = args.last.is_a?(Prism::KeywordHashNode) ? args.last : nil
    return if hash&.elements&.any? { |e| !e.is_a?(Prism::AssocNode) || !e.key.is_a?(Prism::SymbolNode) }

    [hash ? args[0..-2] : args, hash]
  end

  def arity(node, name)
    return if node.safe_navigation? || node.message_loc.nil? || node.message != name || !(defs = uniform(name))

    args, hash = positionals(node)
    return if args.nil? || (hash && !defs.first.keywords)

    required = defs.first.required
    if args.size == required && required.positive?
      stop = args.last.location.end_offset
      start = args.size > 1 ? args[-2].location.end_offset : args.last.location.start_offset
      stop = hash.location.start_offset if hash && args.size == 1
      add('arg_drop', node, nil, '', "every #{name} in the tree requires #{required}, the call passes #{required - 1}: ArgumentError",
          range: [start, stop])
    end
    return unless args.size == required + defs.first.optional

    at, text =
      if args.any? then [args.last.location.end_offset, ', nil']
      elsif hash then [hash.location.start_offset, 'nil, ']
      elsif node.opening_loc then [node.opening_loc.end_offset, 'nil']
      elsif node.receiver && node.block.nil? then [node.message_loc.end_offset, '(nil)']
      end
    return unless at

    add('arg_extra', node, nil, text, "every #{name} in the tree takes at most #{args.size}, the call passes #{args.size + 1}: ArgumentError",
        range: [at, at])
  end

  def plain_string?(node) = node.is_a?(Prism::StringNode) && node.opening_loc && !node.heredoc?

  WRONG = { 'String' => '42', 'Symbol' => '42', 'Integer' => '"x"', 'T::Boolean' => '42' }.freeze
  def literal_kind(node)
    case node
    when Prism::StringNode then 'String' if plain_string?(node)
    when Prism::SymbolNode then 'Symbol' if node.opening_loc&.slice == ':'
    when Prism::IntegerNode then 'Integer'
    when Prism::TrueNode, Prism::FalseNode then 'T::Boolean'
    end
  end

  def literals(node, name)
    return if node.safe_navigation?

    args, hash = positionals(node)
    return if args.nil?

    index, receiver, = CORE_LITERALS[name]
    if index && node.receiver && (receiver.nil? || node.receiver.slice.delete_prefix('::') == receiver) &&
       plain_string?(args[index]) && !INDEX.defs.key?(name)
      add('literal_core', node, args[index].location, '42', "#{name} raises TypeError for an Integer on every receiver")
    end
    defs = uniform(name) or return
    args.each_with_index { |arg, i| typed(node, name, defs, arg) { |d| d.names[i] } }
    hash&.elements&.each { |e| typed(node, name, defs, e.value) { e.key.unescaped } }
  end

  def typed(node, name, defs, arg)
    kind = literal_kind(arg) or return
    types = defs.map { |d| d.types && d.types[yield(d)] }
    return unless types.all? { |t| [kind, "T.nilable(#{kind})"].include?(t) }

    add('literal_sig', node, arg.location, WRONG[kind], "every sig of #{name} declares #{types.first}: TypeError from sorbet-runtime")
  end

  def nil_guard(node, name)
    return unless node.safe_navigation? && !NIL_ANSWERS[name]
    return if name.end_with?('=')

    add('nil_guard', node, node.call_operator_loc, '.', "#{node.receiver.slice.lines.first.strip} can be nil, and nil has no #{name}: NoMethodError",
        void: INDEX.on_nil[name])
  end

  # `void` points stay in the pool and are skipped when drawn: taking them out
  # would reshuffle a draw that was registered before the results were seen.
  def add(family, node, loc, text, why, range: nil, void: false)
    return if @muted.positive?

    start, stop = range || [loc.start_offset, loc.end_offset]
    last = node.closing_loc && !node.closing_loc.slice.match?(/\}|end/) ? node.closing_loc : (node.arguments&.location || node.message_loc) if node.is_a?(Prism::CallNode)
    last ||= node.location
    @found << {
      'family' => family, 'path' => @path, 'start' => start, 'stop' => stop, 'text' => text,
      'lines' => [node.location.start_line, last.end_line], 'why' => why,
      'line' => @src.byteslice(0, start).count("\n") + 1, 'void' => void ? true : false
    }
  end
end

all = SOURCES.flat_map do |path, src|
  points = Points.new(path, src)
  Prism.parse(src).value.accept(points)
  points.found
end

FAMILIES.each_with_index do |family, index|
  pool = all.select { |c| c['family'] == family }.sort_by { |c| [c['path'], c['start'], c['stop'], c['text']] }
  taken = {}
  drawn = pool.shuffle(random: Random.new(SEED + index)).select do |c|
    next if c.delete('void')
    next if !every_point && (taken.size >= per_family || taken[c['path']])

    src = SOURCES.fetch(c['path'])
    mutated = src.byteslice(0, c['start']) + c['text'] + src.byteslice(c['stop']..)
    next unless Prism.parse(mutated).success?

    c['before'] = src.lines[c['line'] - 1].strip
    c['after'] = mutated.lines[c['line'] - 1].strip
    c['sigil'] = src[/^# typed: (\w+)/, 1] || 'none'
    taken[c['path']] = true
  end
  warn "mutate: #{family}: #{pool.size} points, #{drawn.size} drawn"
  drawn.each_with_index { |c, i| puts JSON.generate({ 'id' => format('%s-%02d', family, i + 1) }.merge(c)) }
end
