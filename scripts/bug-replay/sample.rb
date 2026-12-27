#!/usr/bin/env ruby
# frozen_string_literal: true

# sample.rb — the fixed sample of mined pairs, drawn before any checker runs.
#
#   ruby sample.rb draw  ID    print the drawn fix shas, in draw order
#   ruby sample.rb check [ID]  exit 1 unless samples/<id>.tsv holds exactly
#                              the drawn shas, in draw order, each judged
#
# The draw is a pure function of candidates/<file>.jsonl, the seed and the
# size below. Only text signals are eligible: `rename`/`single-token-edit`
# records are refactors far more often than bugs (README, "Real bugs").
#
# samples/<id>.tsv columns (tab-separated, `#` lines are comments):
#   fix_sha  verdict  family  site  reason
#   verdict  bug       Ruby raises NoMethodError/NameError/ArgumentError/
#                      TypeError in the PARENT revision
#            excluded  anything else; `reason` says why, family and site `-`
#   family   nil method constant require arity type
#   site     path:line[,path:line] at the parent: the faulty expression, the
#            line a checker has to blame (path from the repository root)

require 'json'

HERE = ENV.fetch('BUG_REPLAY_HOME', __dir__)
SEED = 20_261_226
DRAWS = {
  'brew' => ['brew.jsonl', 102],
  'rails' => ['rails.jsonl', 30],
  'mastodon' => ['mastodon.jsonl', 19],
  'discourse' => ['discourse-message.jsonl', 12]
}.freeze
SIGNALS = %w[message body rescue-removal].freeze
FAMILIES = %w[nil method constant require arity type].freeze

def draw(id)
  file, size = DRAWS.fetch(id)
  pool = File.readlines(File.join(HERE, 'candidates', file)).map { |l| JSON.parse(l) }
             .select { |r| SIGNALS.include?(r['signal']) }.sort_by { |r| r['fix_sha'] }
  pool.shuffle(random: Random.new(SEED)).first(size)
end

def rows(id)
  File.readlines(File.join(HERE, 'samples', "#{id}.tsv"), chomp: true)
      .reject { |l| l.empty? || l.start_with?('#') }.map { |l| l.split("\t", -1) }
end

def problems(id)
  want = draw(id).map { |r| r['fix_sha'] }
  got = rows(id)
  out = []
  out << "#{id}: shas differ from the draw" unless got.map(&:first) == want
  got.each do |row|
    sha, verdict, family, site, reason = row
    ok = row.size == 5 && reason.length > 5 &&
         case verdict
         when 'bug' then FAMILIES.include?(family) && site =~ /\A[^\s,]+\.rb:[1-9]\d*(,[^\s,]+\.rb:[1-9]\d*)*\z/
         when 'excluded' then family == '-' && site == '-'
         end
    out << "#{id}: #{sha[0, 10]} is not judged" unless ok
  end
  out
end

if $PROGRAM_NAME == __FILE__
  case ARGV[0]
  when 'draw' then draw(ARGV.fetch(1)).each { |r| puts r['fix_sha'] }
  when 'check'
    bad = (ARGV[1] ? [ARGV[1]] : DRAWS.keys).flat_map { |id| problems(id) }
    puts bad.empty? ? 'sample: every drawn pair is judged' : bad
    exit(bad.empty? ? 0 : 1)
  else abort 'usage: sample.rb draw ID | check [ID]'
  end
end
