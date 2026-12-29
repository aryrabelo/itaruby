#!/usr/bin/env ruby
# frozen_string_literal: true

# measure.rb — itaruby, Sorbet and Rigor on the fixed samples: real bugs and
# planted defects. A measurement: it exits 0 whatever the numbers are, 1 when
# it could not measure, and 3 when --compare finds another result. Only `gate`
# judges (CI job `ruler`): 3 when it is red, 1 when it could not judge.
#
#   ruby measure.rb real|planted|all [options]   run the checkers
#   ruby measure.rb time                         wall time on the pinned brew tree
#   ruby measure.rb table [--since REV]          print the score, run nothing
#   ruby measure.rb table --readme               rewrite the score in README.md
#   ruby measure.rb gate --base REV [--out DIR]  itaruby on the four samples
#                                                against the table of REV
#
#   real      samples/*.tsv: both revisions of every pair judged `bug`
#   planted   the samples of mutations/samples.tsv, one edit at a time
#   --only ID[,ID]     repositories (real) or samples (planted)
#   --tools T[,T]      ita (default), sorbet, rigor, rigor_siggen; only itaruby
#                      runs unless another tool is named
#   --compare          write nothing, name every cell that changed
#   --pick N           planted, with --compare: N drawn defects per sample
#   --jobs N           planted, gate: N copies of the tree (itaruby and Sorbet)
#   --use TOOL=VERSION planted: run and record another version of a tool
#   --since REV        table: itaruby at REV next to itaruby now
#
# A run updates only the columns it measured: every other cell of measured/
# stays, and a cell nobody measured is `-`, never MISS. Whoever records or
# compares gets each changed cell by name.
#
# `gate` is red when a HIT of the table at REV is no longer one, or left the
# sample, without a reason of its own in measured/drops.tsv; when that file
# gives a reason for a defect that is seen; and when the table in the tree is
# not the one just measured. The table comes from REV, because the one in the
# tree can be written again and the drop would be gone with it.
#
# The samples are files, never drawn again to measure: mutations/samples.tsv
# holds the sha256 of each one and another file is refused.
#
# measured/tools.tsv says which version and configuration of Sorbet and Rigor
# stands behind each column, and is what a run uses. Sorbet on the `real` pairs
# is the exception: it runs exactly as brew ran it, from Library/Homebrew, with
# the repository's own sorbet/config, sigils and RBIs at that revision, and the
# sorbet-static version its Gemfile.lock pins (the versions brew pinned until
# 2024 are x86_64 only, so on Apple silicon that needs Rosetta).
#
# Rigor takes minutes per run, so its defects are planted in batches, at most
# one per file; each is judged on its own lines. `rigor_siggen` is Rigor after
# one `rigor sig-gen --write` on the clean tree.
#
# HIT means an error or a warning within 3 lines of the site (real) or on the
# lines of the edited call (planted) that the other tree does not have.
# ELSEWHERE is a diagnostic that went away or came up in another place: it is
# read by a human, never counted as a hit.
#
# Environment: BUG_REPLAY_CLONES (default ~/.local/share/itaruby/bug-replay),
# ITA (default target/release/ita of this checkout).

require 'json'
require 'open3'
require 'fileutils'
require 'etc'
require 'digest'
require 'rbconfig'
require_relative 'sample'

CLONES = ENV.fetch('BUG_REPLAY_CLONES', File.expand_path('~/.local/share/itaruby/bug-replay'))
ITA = ENV.fetch('ITA', File.expand_path('../../target/release/ita', __dir__))
SORBETS = File.join(CLONES, 'sorbet-static')
RIGORS = File.join(CLONES, 'rigortype')
WORK = File.join(CLONES, 'measure-worktrees')
CACHE = File.join(CLONES, "measure-cache-#{Process.pid}")
ROOTS = Hash.new('.').merge('brew' => 'Library/Homebrew').freeze
MEASURED = File.join(HERE, 'measured')
TOOLS = %w[ita sorbet rigor rigor_siggen].freeze
NAMES = { 'ita' => 'itaruby', 'sorbet' => 'Sorbet', 'rigor' => 'Rigor', 'rigor_siggen' => 'Rigor + sig-gen' }.freeze
NEAR = 3
PICK_SEED = 20_261_229

Diag = Struct.new(:path, :line, :key, :severity)

def die(message)
  warn "measure: #{message}"
  exit 1
end

def run(*cmd, chdir: '.')
  out, status = Open3.capture2e(*cmd, chdir: chdir)
  [out.force_encoding('UTF-8').scrub, status]
rescue SystemCallError => e
  die("#{cmd.first}: #{e.message}")
end

# Background maintenance races with the lazy blob fetches of a partial clone.
GIT = %w[git -c gc.auto=0 -c maintenance.auto=false].freeze

def git(id, *args)
  out, status = run(*GIT, '-C', File.join(CLONES, id), *args)
  die("git #{args.first(3).join(' ')} in #{id}: #{out.lines.last}") unless status.success?
  out
end

# Runs share the worktrees, so two at once would measure each other's edits.
def lock!
  FileUtils.mkdir_p(WORK)
  $lock = File.open(File.join(WORK, 'lock'), 'w')
  die('another measurement is running') unless $lock.flock(File::LOCK_EX | File::LOCK_NB)
end

# One worktree per repository, moved from revision to revision.
def checkout(id, sha, slot = nil)
  dir = File.join(WORK, [id, slot].compact.join('-'))
  if File.exist?(File.join(dir, '.git'))
    out = status = nil
    3.times do
      out, status = run(*GIT, '-C', dir, 'checkout', '-q', '-f', '--detach', sha)
      break if status.success?
    end
    die("checkout #{id} #{sha}: #{out}") unless status.success?
  else
    git(id, 'worktree', 'prune')
    git(id, 'worktree', 'add', '-q', '-f', '--detach', dir, sha)
  end
  File.join(dir, ROOTS[id])
end

# Exit 1 says "errors found", so it must come with one: a process that died
# with 1 and printed nothing would read as silence everywhere.
def ita(root)
  out, err, status = Open3.capture3(ITA, 'check', '--format=json', '.', chdir: root)
  diags = out.each_line.map do |line|
    d = JSON.parse(line)
    Diag.new(d['path'].delete_prefix('./'), d['line'], "#{d['code']} #{d['message']}", d['severity'])
  end
  expected = diags.any? { |d| d.severity == 'error' } ? 1 : 0
  die("ita exited #{status.exitstatus.inspect} with #{diags.size} diagnostics in #{root}: #{err.lines.last}") unless status.exitstatus == expected
  diags
rescue JSON::ParserError => e
  die("ita in #{root}: unread output: #{e.message[0, 200]}")
end

def sorbet_version(root)
  File.read(File.join(root, 'Gemfile.lock'))[/^    sorbet-static \((\d[\d.]*)/, 1] or die("no sorbet-static in #{root}/Gemfile.lock")
end

def sorbet_binary(version)
  dir = File.join(SORBETS, version)
  binary = Dir.glob(File.join(dir, 'gems', 'sorbet-static-*', 'libexec', 'sorbet')).first
  return binary if binary

  platforms = ['universal-darwin', *(14..25).map { |n| "universal-darwin-#{n}" }.reverse]
  platforms = ["#{Etc.uname[:machine]}-linux"] if RUBY_PLATFORM.include?('linux')
  platforms.each do |platform|
    run('gem', 'install', 'sorbet-static', '-v', version, '--platform', platform, '-i', dir, '--force', '--no-document')
    binary = Dir.glob(File.join(dir, 'gems', 'sorbet-static-*', 'libexec', 'sorbet')).first
    return binary if binary
  end
  die("sorbet-static #{version} could not be installed")
end

# "path:line: message https://srb.help/NNNN". The closing count must be there
# and match, and the exit status must agree with it, so a crash or an unread
# format never passes for silence.
def sorbet(root, version = sorbet_version(root), args = [])
  out, status = run(sorbet_binary(version), '--color=never', *args, chdir: root)
  diags = out.each_line.filter_map do |line|
    m = line.match(%r{\A([^\s:][^:]*):(\d+): (.*) https://srb\.help/(\d+)}) or next
    Diag.new(m[1].delete_prefix('./'), m[2].to_i, "#{m[4]} #{m[3]}", 'error')
  end
  count = out.include?('No errors! Great job.') ? 0 : out[/^Errors: (\d+)/, 1]&.to_i
  die("sorbet in #{root}: read #{diags.size} errors, it reports #{count.inspect}: #{out.lines.last}") unless count == diags.size
  die("sorbet in #{root}: #{status} with #{count} errors") unless status.exited? && status.success? == count.zero?
  diags
end

# "X.Y.Z+rbsA.B.C+activesupportD.E.F": the gem alone pins neither the RBS it
# reads nor the inflector its Rails plugins load. Without activesupport they
# only warn and find less, which would be this measurement's fault, not Rigor's.
def rigor_home(version)
  m = version.match(/\A([\d.]+)\+rbs([\d.]+)\+activesupport([\d.]+)\z/)
  die("a Rigor version reads X.Y.Z+rbsA.B.C+activesupportD.E.F, not #{version}") unless m
  dir = File.join(RIGORS, version)
  return dir if File.exist?(File.join(dir, 'bin', 'rigor'))

  { 'rbs' => m[2], 'activesupport' => m[3], 'rigortype' => m[1] }.each do |name, wanted|
    out, status = run('gem', 'install', name, '-v', wanted, '-i', dir, '--no-document')
    die("gem install #{name} #{wanted}: #{out.lines.last}") unless status.success?
  end
  dir
end

RIGOR_CONFIG = '.rigor-measure.yml'
# Rows that say Rigor itself did not run whole. The same rules at `info` tell
# something about the project, such as a missing db/schema.rb.
RIGOR_BROKEN = /(\A|\.)(load-error|runtime-error|configuration-error|pool-degraded)\z/

def rigor_run(root, version, *args)
  home = rigor_home(version)
  env = { 'GEM_HOME' => home, 'GEM_PATH' => home, 'RUBYOPT' => nil, 'BUNDLE_GEMFILE' => nil }
  Open3.capture3(env, RbConfig.ruby, File.join(home, 'bin', 'rigor'), *args, chdir: root)
end

# Rigor prints absolute paths, in `path` and inside messages. A path that is
# still absolute afterwards would turn every defect into a MISS.
def rigor(root, version)
  out, err, status = rigor_run(root, version, 'check', "--config=#{RIGOR_CONFIG}", '--format=json', '--no-stats', '--no-cache', '--workers=2')
  die("rigor #{status} in #{root}: #{err.lines.last}") unless [0, 1].include?(status.exitstatus)
  list = begin
    JSON.parse(out).fetch('diagnostics')
  rescue JSON::ParserError, KeyError => e
    die("rigor in #{root}: unread output: #{e.message[0, 200]}")
  end
  prefixes = [root, File.realpath(root)].uniq.map { |r| "#{File.expand_path(r)}/" }
  diags = list.map do |d|
    path, text = [d['path'], d['message']].map { |s| prefixes.reduce(s.to_s) { |t, p| t.gsub(p, '') } }
    die("rigor in #{root}: path outside the tree: #{path}") if path.start_with?('/')
    die("rigor in #{root}: #{d['rule']} #{text}") if d['severity'] != 'info' && d['rule'].to_s.match?(RIGOR_BROKEN)
    Diag.new(path.delete_prefix('./'), d['line'], "#{d['rule']} #{text}".gsub(/\s+/, ' '), d['severity'])
  end
  die("rigor in #{root}: #{status} with #{diags.size} diagnostics") if status.exitstatus == 1 && diags.empty?
  diags.reject { |d| d.severity == 'info' }
end

def diagnostics(tool, id, sha)
  file = File.join(CACHE, "#{tool}-#{id}-#{sha}.json")
  unless File.exist?(file)
    list = send(tool, checkout(id, sha))
    FileUtils.mkdir_p(CACHE)
    File.write(file, JSON.generate(list.map(&:to_a)))
  end
  JSON.parse(File.read(file)).map { |d| Diag.new(*d) }
end

# Diagnostics of `after` that `before` does not have, by path and message;
# line drift never makes a surviving diagnostic look new.
def added(before, after)
  left = before.map { |d| [d.path, d.key] }.tally
  after.group_by { |d| [d.path, d.key] }.flat_map do |key, list|
    list.sort_by(&:line).drop(left.fetch(key, 0))
  end
end


# --- the versioned files ------------------------------------------------------
def parse(text) = text.lines(chomp: true).reject { |l| l.empty? || l.start_with?('#') }.map { |l| l.split("\t", -1) }

def measured(name)
  path = File.join(MEASURED, name)
  File.exist?(path) ? parse(File.read(path)) : []
end

def hashes(rows) = rows.drop(1).map { |r| rows.first.zip(r).to_h }

Sample = Struct.new(:id, :repo, :mutants, keyword_init: true) do
  def file = id == 'brew' ? 'planted.tsv' : "planted-#{id}.tsv"
  def keys = mutants.map { |m| [m['id'], m['family'], "#{m['path']}:#{m['line']}"] }
end

def manifest = hashes(parse(File.read(File.join(HERE, 'mutations', 'samples.tsv'))))

def sample(id)
  row = manifest.find { |r| r['sample'] == id } or die("no sample #{id} in mutations/samples.tsv")
  path = File.join(HERE, 'mutations', "#{id}.jsonl")
  text = File.binread(path)
  die("mutations/#{id}.jsonl is not the recorded sample; it is never drawn again to measure") unless Digest::SHA256.hexdigest(text) == row['sha256']
  out = parse(File.read(File.join(HERE, 'mutations', "#{id}-excluded.tsv"))).map(&:first)
  mutants = text.force_encoding('UTF-8').lines.map { |l| JSON.parse(l) }
  unknown = out - mutants.map { |m| m['id'] }
  die("mutations/#{id}-excluded.tsv names #{unknown.join(', ')}") unless unknown.empty?
  mutants.reject! { |m| out.include?(m['id']) }
  die("#{id}: #{mutants.size} defects, samples.tsv says #{row['measured']}") unless mutants.size == row['measured'].to_i
  Sample.new(id: id, repo: row['repo'], mutants: mutants)
end

def pinned(repo)
  File.foreach(File.expand_path('../public-corpora.txt', HERE)).grep(/^#{repo} /).first&.split&.fetch(2) or die("no pin for #{repo}")
end

def hit?(cell) = cell.start_with?('HIT')

# Puts `fresh` ({key => {column => cell}}) into the old rows. Returns the new
# table and one [key, column, before, after] per cell that is not the same.
def merge(old, keys, width, columns, fresh)
  header = old.first || keys
  columns.each { |c| header += [c] unless header.include?(c) }
  rows = old.drop(1).to_h { |r| [r.first(width), old.first.zip(r).to_h] }
  changes = []
  fresh.each do |key, cells|
    row = rows[key] ||= keys.zip(key).to_h
    cells.each do |column, cell|
      before = row.fetch(column, '-')
      changes << [key, column, before, cell] unless before == cell
      row[column] = cell
    end
  end
  [[header, *rows.values.map { |r| header.map { |c| r.fetch(c, '-') } }], changes]
end

def change(before, after)
  if before == '-' then 'first measured'
  elsif hit?(after) && !hit?(before) then 'now seen'
  elsif hit?(before) && !hit?(after) then 'NO LONGER SEEN'
  else 'changed'
  end
end

# Every changed cell by name; a first measurement of a column is one line.
def report(name, changes)
  first, rest = changes.partition { |_, _, before, _| before == '-' }
  first.group_by { |c| c[1] }.each { |column, list| puts "#{name} #{column}: #{list.size} cells first measured" }
  rest.sort_by { |_, _, b, a| change(b, a) }.each do |key, column, before, after|
    puts "#{name} #{column}: #{change(before, after)}: #{key.first(3).join(' ')}: #{before} -> #{after}"
  end
  puts "#{name}: same as measured/" if changes.empty?
end

def store(name, table)
  FileUtils.mkdir_p(MEASURED)
  File.write(File.join(MEASURED, name), table.map { |r| "#{r.join("\t")}\n" }.join)
end

# True when nothing changed.
def record(name, keys, columns, fresh, compare)
  table, changes = merge(measured(name), keys, keys.size, columns, fresh)
  report(name, changes)
  store(name, table) unless compare
  changes.empty?
end

def real(only, tools, compare)
  die('real measures ita and sorbet; its Rigor columns are imported (README)') unless (tools - %w[ita sorbet]).empty?
  fresh_cells = {}
  noise = []
  ids = only || DRAWS.keys
  # rails, mastodon and discourse carry no Sorbet setup.
  run_on = ->(id) { id == 'brew' ? tools : tools - %w[sorbet] }
  ids.each do |id|
    die("no pairs for #{id}") unless DRAWS.key?(id)
    here = run_on.(id)
    subjects = draw(id).to_h { |r| [r['fix_sha'], r] }
    rows(id).each do |sha, verdict, family, site, _|
      next unless verdict == 'bug'

      record = subjects.fetch(sha)
      prefix = ROOTS[id] == '.' ? '' : "#{ROOTS[id]}/"
      sites = site.split(',').map { |s| s.delete_prefix(prefix).split(':') }
      cells = here.map do |tool|
        parent = diagnostics(tool, id, record['parent_sha'])
        fix = diagnostics(tool, id, sha)
        gone = added(fix, parent)
        near = gone.select { |d| sites.any? { |path, line| d.path == path && (d.line - line.to_i).abs <= NEAR } }
        touched = record['files'].map { |f| f.delete_prefix(prefix) }
        fresh = added(parent, fix).select { |d| touched.include?(d.path) }
        fresh.each { |d| noise << [id, sha, tool, "#{d.path}:#{d.line}", d.key] }
        moved = gone.find { |d| touched.include?(d.path) }
        label = if near.any? then "HIT #{near.first.key}"
                elsif moved then "ELSEWHERE #{moved.path}:#{moved.line} #{moved.key}"
                else 'MISS'
                end
        [label, fresh.size]
      end
      fresh_cells[[id, sha, family, site.split(',').first]] = here.zip(cells).flat_map { |t, (label, new)| [[t, label], ["#{t}_new", new.to_s]] }.to_h
      warn "real #{id} #{sha[0, 10]} #{cells.map(&:first).join(' | ')}"
    end
  end
  same = record('real.tsv', %w[repo fix_sha family site], tools.flat_map { |t| [t, "#{t}_new"] }, fresh_cells, compare)
  old = measured('noise.tsv').drop(1)
  kept = old.reject { |r| ids.include?(r[0]) && run_on.(r[0]).include?(r[2]) }
  rows = (kept + noise).sort
  (noise - old).each { |r| puts "noise.tsv: new: #{r.join(' ')}" }
  (old - rows).each { |r| puts "noise.tsv: gone: #{r.join(' ')}" }
  store('noise.tsv', [%w[repo fix_sha tool site diagnostic], *rows]) unless compare
  same && rows == old.sort
end

# Applies the edits, yields, and always puts the files back.
def plant(root, mutants)
  sources = mutants.to_h { |m| [m['path'], File.binread(File.join(root, m['path']))] }
  die('two defects in one file') unless sources.size == mutants.size
  begin
    mutants.each do |m|
      s = sources[m['path']]
      File.binwrite(File.join(root, m['path']), s.byteslice(0, m['start']) + m['text'].b + s.byteslice(m['stop']..))
    end
    yield
  ensure
    sources.each { |path, s| File.binwrite(File.join(root, path), s) }
  end
end

def judge(mutant, fresh)
  here = fresh.find { |d| d.path == mutant['path'] && d.line.between?(*mutant['lines']) }
  return "HIT #{here.key}" if here

  fresh.any? ? "ELSEWHERE #{fresh.first.path}:#{fresh.first.line} #{fresh.first.key}" : 'MISS'
end

# One defect at a time, on `jobs` copies of the tree.
def alone(sample, jobs, &check)
  roots = Array.new(jobs) { |n| checkout(sample.repo, pinned(sample.repo), "copy#{n}") }
  base = check.call(roots.first)
  queue = Queue.new
  sample.mutants.each { |m| queue << m }
  queue.close
  cells = {}
  roots.map do |root|
    Thread.new do
      while (m = queue.pop)
        cells[m['id']] = judge(m, added(base, plant(root, [m]) { check.call(root) }))
        warn "planted #{sample.id} #{m['id']} #{cells[m['id']]}"
      end
    end
  end.each(&:join)
  [base, cells]
end

# At most one defect per file and batch; what comes up in a file nobody edited
# belongs to no defect and is only printed.
def batches(mutants)
  mutants.group_by { |m| m['path'] }.values.each_with_object([]) do |group, sets|
    group.each_with_index { |m, i| (sets[i] ||= []) << m }
  end
end

def together(sample, root, &check)
  base = check.call(root)
  cells = {}
  batches(sample.mutants).each_with_index do |batch, i|
    fresh = added(base, plant(root, batch) { check.call(root) })
    mine, stray = fresh.partition { |d| batch.any? { |m| m['path'] == d.path } }
    stray.each { |d| warn "stray #{sample.id} batch #{i + 1}: #{d.path}:#{d.line} #{d.key}" }
    batch.each { |m| cells[m['id']] = judge(m, mine.select { |d| d.path == m['path'] }) }
    warn "planted #{sample.id} batch #{i + 1}: #{batch.size} defects, #{batch.count { |m| hit?(cells[m['id']]) }} seen"
  end
  [base, cells]
end

def rigor_root(sample, tool, version, config)
  root = checkout(sample.repo, pinned(sample.repo), tool)
  run(*GIT, 'clean', '-fdxq', chdir: root)
  FileUtils.cp(File.join(HERE, 'rigor', config), File.join(root, RIGOR_CONFIG))
  return root unless tool == 'rigor_siggen'

  out, err, status = rigor_run(root, version, 'sig-gen', '--write', "--config=#{RIGOR_CONFIG}")
  written = Dir.glob(File.join(root, 'sig/**/*.rbs')).size
  die("sig-gen in #{root}: #{status}, #{written} files: #{(err + out).lines.last}") unless status.success? && written.positive?
  warn "sig-gen #{sample.id}: #{written} files"
  root
end

def tool_row(tool, sample) = hashes(measured('tools.tsv')).find { |r| r['tool'] == tool && r['sample'] == sample.id }

def diagnose(tool, sample, jobs, version)
  return alone(sample, jobs) { |root| ita(root) } if tool == 'ita'

  row = tool_row(tool, sample) or die("measured/tools.tsv has no #{tool} for #{sample.id}")
  version ||= row['version']
  return alone(sample, jobs) { |root| sorbet(root, version, row['config'].split - ['-']) } if tool == 'sorbet'

  root = rigor_root(sample, tool, version, row['config'])
  together(sample, root) { |r| rigor(r, version) }
end

def planted(ids, tools, compare, pick:, jobs:, use:)
  (ids || manifest.map { |r| r['sample'] }).map do |id|
    sample = sample(id)
    keys = %w[mutant family site]
    old = measured(sample.file)
    die("measured/#{sample.file} is not about this sample") unless old.empty? || old.drop(1).map { |r| r.first(3) } == sample.keys
    sample.mutants = sample.mutants.sample(pick, random: Random.new(PICK_SEED)) if pick
    tools.map do |tool|
      base, cells = diagnose(tool, sample, jobs, use[tool])
      same = record(sample.file, keys, [tool], sample.keys.to_h { |k| [k, { tool => cells.fetch(k.first) }] }, compare)
      if use[tool] && !compare
        merge(measured('tools.tsv'), %w[tool sample], 2, %w[version], { [tool, id] => { 'version' => use[tool] } }).first.then { |t| store('tools.tsv', t) }
      end
      next same if tool == 'ita' # scripts/public-baseline/ holds its clean tree

      errors = base.count { |d| d.severity == 'error' }.to_s
      record('clean.tsv', %w[project tool], %w[errors], { [sample.repo, tool] => { 'errors' => errors } }, compare) && same
    end.all?
  end.all?
end

def time
  root = checkout('brew', pinned('brew'))
  binary = sorbet_binary(sorbet_version(root))
  puts "tree: brew #{pinned('brew')}; sorbet-static #{sorbet_version(root)}; load before: #{`uptime`[/load.*/]}"
  runs = { 'ita' => [ITA, 'check', '--format=json', '.'], 'sorbet' => [binary, '--color=never'] }
  # The warmup also proves that both invocations work: each dies on a failure.
  ita(root)
  sorbet(root)
  walls = Hash.new { |h, k| h[k] = [] }
  10.times do
    runs.each do |tool, cmd|
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      _, status = Open3.capture2e(*cmd, chdir: root)
      walls[tool] << (Process.clock_gettime(Process::CLOCK_MONOTONIC) - start)
      die("#{tool}: #{status} while timing") unless status.exited? && status.exitstatus < 126
    end
  end
  walls.each { |tool, w| puts format('%-7s median %.2f s  min %.2f  max %.2f  (10 runs)', tool, w.sort[4..5].sum / 2, w.min, w.max) }
  puts "load after: #{`uptime`[/load.*/]}"
end

# --- the score ----------------------------------------------------------------
# Reads scripts/<path> as it is now, or as it was at `rev`; nil when absent.
def versioned(path, rev)
  unless rev
    return $fresh[path] if $fresh&.key?(path)

    file = File.expand_path("../#{path}", HERE)
    return File.exist?(file) ? File.read(file) : nil
  end
  out, _, status = Open3.capture3('git', 'show', "#{rev}:scripts/#{path}", chdir: HERE)
  status.success? ? out.force_encoding('UTF-8') : nil
end

def rows_at(path, rev) = (text = versioned(path, rev)) ? hashes(parse(text)) : []

# "56", "0 of 16" when only some rows were measured, "-" when none was.
def score(rows, tool)
  cells = rows.map { |r| r[tool] || '-' }.reject { |c| c == '-' }
  return '-' if cells.empty?

  hits = cells.count { |c| hit?(c) }
  cells.size == rows.size ? hits.to_s : "#{hits} of #{cells.size}"
end

def markdown(header, rows)
  ["| #{header.join(' | ')} |", "|---|#{'---:|' * (header.size - 1)}", *rows.map { |r| "| #{r.join(' | ')} |" }, '']
end

# [errors, read, false, true, undecided] of itaruby on a clean tree: the
# baseline says which errors, measured/clean-read.tsv what each one is.
def baseline_errors(project, rev, verdicts)
  text = versioned("public-baseline/#{project}.jsonl", rev) or return Array.new(5, '-')
  errors = text.lines.map { |l| JSON.parse(l) }.select { |d| d['severity'] == 'error' }
  prefix = "#{project}/#{"#{ROOTS[project]}/" unless ROOTS[project] == '.'}"
  known = verdicts.select { |v| v['project'] == project && v['tool'] == 'ita' }.to_h { |v| [[v['site'], v['diagnostic']], v['verdict']] }
  [errors.size, *tally(errors.map { |d| known["#{d['path'].delete_prefix(prefix)}:#{d['line']}".then { |s| [s, "#{d['code']} #{d['message']}"] }] }.compact)]
end

def tally(verdicts) = [verdicts.size, *%w[false true undecided].map { |v| verdicts.count(v) }]

def planted_tables(since)
  samples = manifest.map { |r| sample(r['sample']) }
  now = samples.to_h { |s| [s.id, rows_at("bug-replay/measured/#{s.file}", nil)] }
  old = samples.to_h { |s| [s.id, since ? rows_at("bug-replay/measured/#{s.file}", since) : []] }
  names = TOOLS.map { |t| NAMES[t] }
  names.unshift('itaruby before') if since
  before = ->(rows) { since ? [score(rows, 'ita')] : [] }
  lines = ['Planted defects seen:', '']
  lines += markdown(['sample', 'defects', *names], samples.map { |s| [s.id, s.mutants.size, *before.(old[s.id]), *TOOLS.map { |t| score(now[s.id], t) }] })
  lines += ['The same by family, all samples:', '']
  families = now.values.flatten.map { |r| r['family'] }.uniq
  of = ->(sets, family) { sets.values.flatten.select { |r| r['family'] == family } }
  lines += markdown(['family', 'defects', *names], families.map { |f| [f, of.(now, f).size, *before.(of.(old, f)), *TOOLS.map { |t| score(of.(now, f), t) }] })
  return lines unless since

  moved = samples.flat_map do |s|
    was = old[s.id].to_h { |r| [r['mutant'], r['ita'] || '-'] }
    now[s.id].filter_map do |r|
      b = was.fetch(r['mutant'], '-')
      next if b == '-' || hit?(b) == hit?(r['ita'])

      "- #{change(b, r['ita'])}: #{s.id} #{r['mutant']} `#{r['site']}`: `#{(hit?(r['ita']) ? r['ita'] : b).delete('`')}`"
    end
  end
  lines + ["itaruby, defects that changed since #{since}: #{moved.size}", '', *moved.sort, *('' if moved.any?)]
end

def clean_table(since)
  verdicts = rows_at('bug-replay/measured/clean-read.tsv', nil)
  counts = rows_at('bug-replay/measured/clean.tsv', nil).to_h { |r| [[r['project'], r['tool']], r['errors']] }
  rows = manifest.map { |r| r['repo'] }.uniq.flat_map do |project|
    before = since ? [[project, 'itaruby before', *baseline_errors(project, since, verdicts)]] : []
    others = TOOLS.drop(1).map do |t|
      read = verdicts.select { |v| v['project'] == project && v['tool'] == t }.map { |v| v['verdict'] }
      [project, NAMES[t], counts.fetch([project, t], '-'), *(read.empty? ? [0, '-', '-', '-'] : tally(read))]
    end
    [*before, [project, 'itaruby', *baseline_errors(project, nil, verdicts)], *others]
  end
  ['Errors on the clean tree, and what reading them said:', '', *markdown(%w[project tool errors read false true undecided], rows)]
end

def real_table(since)
  now, old = [nil, since].map { |rev| rows_at('bug-replay/measured/real.tsv', rev).group_by { |r| r['repo'] } }
  names = [*('itaruby before' if since), 'itaruby', 'Sorbet', 'Rigor']
  rows = now.map { |repo, list| [repo, list.size, *(score(old.fetch(repo, []), 'ita') if since), *%w[ita sorbet rigor].map { |t| score(list, t) }] }
  ['Real bugs seen, before their fix:', '', *markdown(['repo', 'bugs', *names], rows)]
end

def table(since)
  _, status = run('git', 'rev-parse', '--verify', '-q', "#{since}^{commit}", chdir: HERE) if since
  die("no revision #{since}") if since && !status.success?
  [*planted_tables(since), *clean_table(since), *real_table(since)].join("\n")
end

SCORE = /(?<=<!-- score:begin -->\n).*?(?=<!-- score:end -->)/m

def readme!
  path = File.join(HERE, 'README.md')
  text = File.read(path)
  die('README.md has no score block') unless text.match?(SCORE)
  File.write(path, text.sub(SCORE) { "\n#{table(nil)}\n" })
end

# --- the gate -----------------------------------------------------------------
DROPS = %w[sample mutant reason].freeze

# The scripts/bug-replay files of REV. Whatever cannot be read stops the run:
# "no drop" is only said of a table that was read.
def base_file(rev, path)
  listed, err, status = Open3.capture3('git', 'ls-tree', '--name-only', rev, "bug-replay/#{path}", chdir: File.expand_path('..', HERE))
  die("the base #{rev} cannot be read: #{err.lines.last}") unless status.success?
  return if listed.empty?

  versioned("bug-replay/#{path}", rev) or die("the base #{rev} has bug-replay/#{path}, but it cannot be read")
end

# {sample => {mutant => [cell, site, definition]}} of the table at REV.
def base_cells(rev)
  _, err, status = Open3.capture3('git', 'rev-parse', '--verify', '-q', "#{rev}^{commit}", chdir: HERE)
  die("the base #{rev} cannot be read #{err.lines.last}") unless status.success?
  list, _, status = Open3.capture3('git', 'ls-tree', '--name-only', rev, 'bug-replay/measured/', chdir: File.expand_path('..', HERE))
  names = list.lines(chomp: true).map { |l| File.basename(l) }.grep(/\Aplanted(-.+)?\.tsv\z/)
  die("the base #{rev} has no planted table") if !status.success? || names.empty?
  known = base_file(rev, 'mutations/samples.tsv')
  lost = known ? hashes(parse(known)).map { |r| Sample.new(id: r['sample']).file } - names : []
  die("the base #{rev} names samples without a table: #{lost.join(', ')}") if lost.any?
  names.to_h do |name|
    id = name == 'planted.tsv' ? 'brew' : name[/\Aplanted-(.+)\.tsv\z/, 1]
    rows = hashes(parse(base_file(rev, "measured/#{name}")))
    drawn = base_file(rev, "mutations/#{id}.jsonl") or die("the base #{rev} has #{name} and not its sample")
    defects = drawn.lines.to_h { |l| JSON.parse(l).then { |m| [m['id'], m] } }
    left_out = parse(base_file(rev, "mutations/#{id}-excluded.tsv").to_s).map(&:first)
    # A row missing from the base would be a hit nobody can lose.
    bad = rows.map { |r| r['mutant'] } != defects.keys - left_out || rows.any? { |r| !r['ita'].to_s.match?(/\A(HIT |ELSEWHERE |MISS\z)/) }
    die("the base #{rev} has an unread #{name}") if bad
    [id, rows.to_h { |r| [r['mutant'], [r['ita'], r['site'], defects[r['mutant']]]] }]
  end
end

# {[sample, mutant] => reason}, and what is wrong with the file itself.
def drop_reasons(text)
  rows = parse(text)
  bad = []
  bad << 'the header is not sample, mutant, reason' unless rows.first == DROPS
  reasons = {}
  rows.drop(1).each do |r|
    name = r.first(2).join(' ')
    if r.size != 3 || r.any? { |c| c.strip.empty? } then bad << "#{name}: a row is sample, mutant and a written reason"
    elsif reasons.key?(r.first(2)) then bad << "#{name}: written twice"
    else reasons[r.first(2)] = r[2]
    end
  end
  [reasons, bad]
end

# `before` as base_cells gives it, `now` {sample => {mutant => [cell, site,
# definition]}} as measured, `table` {sample => {mutant => cell}} as the tree
# records it, `old` the names whose reason the base already had.
def verdict(before, now, table, reasons, old = [])
  red = []
  notes = []
  (now.keys - before.keys).each { |id| notes << "first measurement: #{id}, #{now[id].size} defects, nothing to compare with" }
  before.each do |id, defects|
    defects.each do |mutant, (cell, site, definition)|
      next unless hit?(cell)

      after, _, current = now.dig(id, mutant)
      # Another defect under the same name is not the one that was seen.
      gone = after.nil? || current != definition
      next if !gone && hit?(after)

      what = "#{id} #{mutant} `#{site}`: was `#{cell.delete('`')}`, #{gone ? 'left the sample' : "is `#{after.delete('`')}`"}"
      if (reason = reasons[[id, mutant]]) then notes << "dropped, with a reason: #{what}. Reason: #{reason}"
      else red << "DROPPED: #{what}. Write why in scripts/bug-replay/measured/drops.tsv, or see it again"
      end
    end
  end
  reasons.each_key do |id, mutant|
    after, = now.dig(id, mutant)
    if after && hit?(after) then red << "REASON LEFT OVER: #{id} #{mutant} is seen; take its line out of drops.tsv"
    elsif after.nil? && !before.dig(id, mutant) && !old.include?([id, mutant]) then red << "REASON FOR NOTHING: there is no #{id} #{mutant}"
    end
  end
  stale = now.flat_map do |id, defects|
    defects.filter_map do |mutant, (cell, site)|
      was = table.dig(id, mutant) || '-'
      "#{change(was, cell)}: #{id} #{mutant} `#{site}`: `#{was.delete('`')}` -> `#{cell.delete('`')}`" unless was == cell
    end
  end
  red << "TABLE NOT UPDATED: #{stale.size} cells. Run `ruby scripts/bug-replay/measure.rb planted --jobs 3`, or commit the tables of the artifact" if stale.any?
  [red, notes, stale]
end

def gate(rev, jobs, out)
  before = base_cells(rev)
  old = base_file(rev, 'measured/drops.tsv').then { |t| t ? drop_reasons(t).first.keys : [] }
  path = File.join(MEASURED, 'drops.tsv')
  die('measured/drops.tsv is missing') unless File.exist?(path)
  reasons, bad = drop_reasons(File.read(path))
  now = {}
  table = {}
  $fresh = {}
  manifest.each do |row|
    s = sample(row['sample'])
    recorded = measured(s.file)
    table[s.id] = recorded.empty? ? {} : hashes(recorded).to_h { |r| [r['mutant'], r['ita']] }
    _, cells = alone(s, jobs) { |root| ita(root) }
    now[s.id] = s.mutants.to_h { |m| [m['id'], [cells.fetch(m['id']), "#{m['path']}:#{m['line']}", m]] }
    # Rows of defects that left the sample go; the other columns stay.
    keep = recorded.empty? ? [] : [recorded.first, *recorded.drop(1).select { |r| s.keys.include?(r.first(3)) }]
    fresh, = merge(keep, %w[mutant family site], 3, ['ita'], s.keys.to_h { |k| [k, { 'ita' => cells.fetch(k.first) }] })
    $fresh["bug-replay/measured/#{s.file}"] = fresh.map { |r| "#{r.join("\t")}\n" }.join
  end
  if out
    FileUtils.mkdir_p(out)
    $fresh.each { |name, text| File.write(File.join(out, File.basename(name)), text) }
  end
  red, notes, stale = verdict(before, now, table, reasons, old)
  red = bad.map { |b| "BAD drops.tsv: #{b}" } + red
  puts "## Ruler: #{red.empty? ? 'green' : 'RED'}", ''
  { nil => red, 'Told, not red:' => notes, 'Cells that are not the ones in the table:' => stale }.each do |title, list|
    next if list.empty?

    puts(title, '') if title
    puts list.map { |l| "- #{l}" }, ''
  end
  puts planted_tables(rev)
  red.empty?
end

def option(name)
  i = ARGV.index(name) or return
  value = ARGV[i + 1]
  die("#{name} needs a value") if value.nil? || value.start_with?('--')
  value
end

if $PROGRAM_NAME == __FILE__
  mode = ARGV.shift
  die('usage: measure.rb real|planted|time|all|table|gate [options]; see the header') unless %w[real planted time all table gate].include?(mode)
  if mode == 'gate'
    base = option('--base') or die('gate needs --base REV: the table it compares with')
    die("no ita at #{ITA}; cargo build --release first") unless File.executable?(ITA)
    lock!
    exit(gate(base, (option('--jobs') || 1).to_i, option('--out')) ? 0 : 3)
  end
  if mode == 'table'
    ARGV.include?('--readme') ? readme! : puts(table(option('--since')))
    exit
  end
  compare = ARGV.include?('--compare')
  only = option('--only')&.split(',')
  tools = (option('--tools') || 'ita').split(',')
  die("unknown tool: #{(tools - TOOLS).join(', ')}") unless (tools - TOOLS).empty?
  pick = option('--pick')&.to_i
  use = option('--use').to_s.split(',').to_h { |u| u.split('=', 2) }
  die('--pick needs --compare: a part of a sample is never recorded') if pick && !compare
  die('--use names a tool that is not in --tools') unless (use.keys - (tools - ['ita'])).empty?
  die("no ita at #{ITA}; cargo build --release first") if (tools.include?('ita') || mode == 'time') && !File.executable?(ITA)
  DRAWS.each_key { |id| problems(id).then { |bad| die(bad.join('; ')) unless bad.empty? } }
  lock!
  same = true
  begin
    same &= real(only, tools, compare) if %w[real all].include?(mode)
    same &= planted(only, tools, compare, pick: pick, jobs: (option('--jobs') || 1).to_i, use: use) if %w[planted all].include?(mode)
    time if %w[time all].include?(mode)
  ensure
    FileUtils.rm_rf(CACHE)
  end
  exit 3 if compare && !same
end
