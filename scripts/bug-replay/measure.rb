#!/usr/bin/env ruby
# frozen_string_literal: true

# measure.rb — itaruby against Sorbet on the fixed sample and on the planted
# defects. A measurement, never a gate: it exits 0 whatever the numbers are,
# 1 when it could not measure, and 3 when --compare finds another result.
#
#   ruby measure.rb real|planted|time|all [--compare] [--only ID]
#
#   real      samples/*.tsv: both revisions of every pair judged `bug`
#   planted   mutations/brew.jsonl minus brew-excluded.tsv, one edit at a time
#   time      wall time of both checkers, alternating, on the pinned tree
#   --compare write to a scratch directory and compare with measured/*.tsv
#
# Sorbet runs on brew only, exactly as brew runs it: from Library/Homebrew,
# with the repository's own sorbet/config, sigils and RBIs at that revision,
# and the sorbet-static version its Gemfile.lock pins (downloaded once under
# SORBETS; the versions brew pinned until 2024 are x86_64 only, so on Apple
# silicon `real` needs Rosetta). rails, mastodon and discourse carry no Sorbet
# setup, so only itaruby is measured there, and the two populations are never
# added up.
#
# HIT means a diagnostic within 3 lines of the site (real) or on the lines of
# the edited call (planted). ELSEWHERE is a diagnostic that went away or came
# up in another place: it is read by a human, never counted as a hit.
#
# Environment: BUG_REPLAY_CLONES (default ~/.local/share/itaruby/bug-replay),
# ITA (default target/release/ita of this checkout).

require 'json'
require 'open3'
require 'fileutils'
require 'etc'
require_relative 'sample'

CLONES = ENV.fetch('BUG_REPLAY_CLONES', File.expand_path('~/.local/share/itaruby/bug-replay'))
ITA = ENV.fetch('ITA', File.expand_path('../../target/release/ita', __dir__))
SORBETS = File.join(CLONES, 'sorbet-static')
WORK = File.join(CLONES, 'measure-worktrees')
CACHE = File.join(CLONES, "measure-cache-#{Process.pid}")
ROOTS = Hash.new('.').merge('brew' => 'Library/Homebrew').freeze
PLANTED_SHA = File.foreach(File.expand_path('../public-corpora.txt', __dir__)).grep(/^brew /).first.split[2]
NEAR = 3

Diag = Struct.new(:path, :line, :key)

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
def checkout(id, sha)
  dir = File.join(WORK, id)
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

def ita(root)
  out, err, status = Open3.capture3(ITA, 'check', '--format=json', '.', chdir: root)
  die("ita exited #{status.exitstatus} in #{root}: #{err.lines.last}") unless [0, 1].include?(status.exitstatus)
  out.each_line.map do |line|
    d = JSON.parse(line)
    Diag.new(d['path'].delete_prefix('./'), d['line'], "#{d['code']} #{d['message']}")
  end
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
def sorbet(root)
  out, status = run(sorbet_binary(sorbet_version(root)), '--color=never', chdir: root)
  diags = out.each_line.filter_map do |line|
    m = line.match(%r{\A([^\s:][^:]*):(\d+): (.*) https://srb\.help/(\d+)}) or next
    Diag.new(m[1].delete_prefix('./'), m[2].to_i, "#{m[4]} #{m[3]}")
  end
  count = out.include?('No errors! Great job.') ? 0 : out[/^Errors: (\d+)/, 1]&.to_i
  die("sorbet in #{root}: read #{diags.size} errors, it reports #{count.inspect}: #{out.lines.last}") unless count == diags.size
  die("sorbet in #{root}: #{status} with #{count} errors") unless status.exited? && status.success? == count.zero?
  diags
end

def tools(id) = id == 'brew' ? %w[ita sorbet] : %w[ita]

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

def real(only)
  rows = []
  noise = []
  (only ? [only] : DRAWS.keys).each do |id|
    subjects = draw(id).to_h { |r| [r['fix_sha'], r] }
    rows(id).each do |sha, verdict, family, site, _|
      next unless verdict == 'bug'

      record = subjects.fetch(sha)
      prefix = ROOTS[id] == '.' ? '' : "#{ROOTS[id]}/"
      sites = site.split(',').map { |s| s.delete_prefix(prefix).split(':') }
      cells = tools(id).map do |tool|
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
      cells << ['-', '-'] if cells.size == 1
      rows << [id, sha, family, site.split(',').first, *cells.flatten]
      warn "real #{id} #{sha[0, 10]} #{cells.map(&:first).join(' | ')}"
    end
  end
  { 'real.tsv' => [%w[repo fix_sha family site ita ita_new sorbet sorbet_new], *rows],
    'noise.tsv' => [%w[repo fix_sha tool site diagnostic], *noise.sort] }
end

def planted
  excluded = File.readlines(File.join(HERE, 'mutations', 'brew-excluded.tsv')).reject { |l| l.start_with?('#') }.map { |l| l.split("\t").first }
  mutants = File.readlines(File.join(HERE, 'mutations', 'brew.jsonl')).map { |l| JSON.parse(l) }.reject { |m| excluded.include?(m['id']) }
  root = checkout('brew', PLANTED_SHA)
  base = tools('brew').to_h { |t| [t, send(t, root)] }
  rows = mutants.map do |m|
    file = File.join(root, m['path'])
    source = File.binread(file)
    begin
      File.binwrite(file, source.byteslice(0, m['start']) + m['text'].b + source.byteslice(m['stop']..))
      cells = base.map do |tool, before|
        fresh = added(before, send(tool, root))
        here = fresh.select { |d| d.path == m['path'] && d.line.between?(*m['lines']) }
        if here.any? then "HIT #{here.first.key}"
        else fresh.any? ? "ELSEWHERE #{fresh.first.path}:#{fresh.first.line} #{fresh.first.key}" : 'MISS'
        end
      end
    ensure
      File.binwrite(file, source)
    end
    warn "planted #{m['id']} #{cells.join(' | ')}"
    [m['id'], m['family'], "#{m['path']}:#{m['line']}", *cells]
  end
  { 'planted.tsv' => [%w[mutant family site ita sorbet], *rows] }
end

def time
  root = checkout('brew', PLANTED_SHA)
  binary = sorbet_binary(sorbet_version(root))
  puts "tree: brew #{PLANTED_SHA}; sorbet-static #{sorbet_version(root)}; load before: #{`uptime`[/load.*/]}"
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

if $PROGRAM_NAME == __FILE__
  mode = ARGV.shift
  die('usage: measure.rb real|planted|time|all [--compare] [--only ID]') unless %w[real planted time all].include?(mode)
  only = (i = ARGV.index('--only')) && ARGV[i + 1]
  die("no ita at #{ITA}; cargo build --release first") unless File.executable?(ITA)
  DRAWS.each_key { |id| problems(id).then { |bad| die(bad.join('; ')) unless bad.empty? } }
  lock!
  tables = {}
  begin
    tables.merge!(real(only)) if %w[real all].include?(mode)
    tables.merge!(planted) if %w[planted all].include?(mode)
    time if %w[time all].include?(mode)
  ensure
    FileUtils.rm_rf(CACHE)
  end
  differs = tables.reject do |name, table|
    text = table.map { |r| "#{r.join("\t")}\n" }.join
    path = File.join(HERE, 'measured', name)
    if ARGV.include?('--compare')
      same = File.exist?(path) && File.read(path) == text
      puts "#{name}: #{same ? 'same as measured/' : 'DIFFERS from measured/'}"
      File.write("#{path}.new", text) unless same
      same
    else
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
      true
    end
  end
  exit 3 unless differs.empty?
end
