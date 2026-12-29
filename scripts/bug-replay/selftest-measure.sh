#!/usr/bin/env bash
# selftest-measure.sh — two-sided proof of the ruler (measure.rb planted, its
# comparison and its table) on fake checkers and a two-file repository. Needs
# Ruby and git, no cargo and no network. selftest.sh runs it too.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SCRATCH=${1:-$HOME/Sites/temp-files/$(date +%Y%m%d-%H%M%S)-ruler-selftest-$$}
FAILED=0
fail() { printf 'FAIL %s\n' "$1"; FAILED=1; }
pass() { printf 'PASS %s\n' "$1"; }

LAB=$SCRATCH/scripts/bug-replay
CLONES=$SCRATCH/clones
mkdir -p "$LAB/mutations" "$LAB/measured" "$LAB/rigor" "$CLONES/brew/Library/Homebrew"
cp -R "$HERE/candidates" "$HERE/samples" "$HERE"/*.rb "$LAB/"

# The pinned tree: b.rb already has one diagnostic, so silence is not the base.
printf 'def a\n  one\nend\n' >"$CLONES/brew/Library/Homebrew/a.rb"
printf 'def b\n  two\n  old_bad\nend\n' >"$CLONES/brew/Library/Homebrew/b.rb"
git -C "$CLONES/brew" init -q
git -C "$CLONES/brew" add .
git -C "$CLONES/brew" -c user.email=t@t -c user.name=t commit -qm base
printf 'brew https://example.invalid/brew %s 1\n' "$(git -C "$CLONES/brew" rev-parse HEAD)" >"$SCRATCH/scripts/public-corpora.txt"

# Three defects, two of them in one file: `one` and `two` become `*_bad`, which
# the fakes report, and `def b` becomes `def c`, which none of them sees.
ruby -rjson -rdigest -e '
  m = [["m-01", "a.rb", 8, 11, "one_bad", 2], ["m-02", "b.rb", 8, 11, "two_bad", 2], ["m-03", "b.rb", 4, 5, "c", 1], ["m-04", "a.rb", 4, 5, "z", 1]]
  text = m.map { |id, path, a, b, t, l| JSON.generate("id" => id, "family" => "method", "path" => path, "start" => a, "stop" => b, "text" => t, "lines" => [l, l], "line" => l) + "\n" }.join
  Dir.chdir(ARGV[0])
  File.write("mutations/brew.jsonl", text)
  File.write("mutations/brew-excluded.tsv", "# id\treason\nm-04\tleft out on purpose\n")
  File.write("mutations/samples.tsv", "sample\trepo\tmeasured\tsha256\nbrew\tbrew\t3\t#{Digest::SHA256.hexdigest(text)}\n")
  File.write("measured/tools.tsv", "tool\tsample\tversion\tconfig\nsorbet\tbrew\t9.9.9\t-\nrigor\tbrew\t9.9.9+rbs1+activesupport1\tbrew.yml\nrigor_siggen\tbrew\t9.9.9+rbs1+activesupport1\tbrew.yml\n")
  File.write("rigor/brew.yml", "paths: [.]\n")' "$LAB"

# One fake for the three output formats. $SCRATCH/mode changes how it behaves.
cat >"$SCRATCH/fake.rb" <<'RB'
require 'json'
mode = File.exist?(File.join(__dir__, 'mode')) ? File.read(File.join(__dir__, 'mode')).strip : ''
name = File.basename($PROGRAM_NAME)
abort 'Segmentation fault' if mode == 'crash'
if ARGV[0] == 'sig-gen'
  Dir.mkdir('sig')
  File.write('sig/a.rbs', '')
  exit
end
seen = Dir.glob('*.rb').sort.flat_map do |f|
  File.readlines(f).each_with_index.filter_map { |l, i| [f, i + 1, l[/\w+_bad|def c\b/]] if l.match?(mode == 'sharp' ? /_bad|def c\b/ : /_bad/) }
end
seen.reject! { |_, _, w| w == 'two_bad' } if mode == 'blind'
case name
when 'ita'
  seen.each { |f, l, w| puts JSON.generate('path' => "./#{f}", 'line' => l, 'code' => 'E0101', 'message' => w, 'severity' => 'error') }
when 'sorbet'
  seen.each { |f, l, w| puts "#{f}:#{l}: #{w} https://srb.help/7003" }
  puts "Errors: #{seen.size}"
when 'rigor'
  if mode == 'garbage'
    puts 'not json'
    exit 1
  end
  root = mode == 'elsewhere' ? '/nowhere' : Dir.pwd
  list = seen.map { |f, l, w| { 'path' => "#{root}/#{f}", 'line' => l, 'rule' => 'call.x', 'message' => "#{w} in #{root}/#{f}", 'severity' => 'error' } }
  list << { 'path' => "#{root}/a.rb", 'line' => 2, 'rule' => 'load-error', 'message' => 'about the project', 'severity' => 'info' }
  list << { 'path' => '.rigor.yml', 'line' => 1, 'rule' => 'load-error', 'message' => 'plugin', 'severity' => 'error' } if mode == 'broken'
  puts JSON.generate('diagnostics' => list)
end
exit 1 if seen.any?
RB
SRB=$CLONES/sorbet-static/9.9.9/gems/sorbet-static-9.9.9/libexec
RIG=$CLONES/rigortype/9.9.9+rbs1+activesupport1/bin
mkdir -p "$SRB" "$RIG"
RUBY=$(ruby -e 'print RbConfig.ruby')
for name in "$SCRATCH/ita" "$SRB/sorbet"; do
  printf '#!/bin/sh\nexec "%s" -e '\''$PROGRAM_NAME = "%s"; load "%s"'\'' -- "$@"\n' "$RUBY" "$(basename "$name")" "$SCRATCH/fake.rb" >"$name"
  chmod +x "$name"
done
printf '$PROGRAM_NAME = "rigor"\nload "%s"\n' "$SCRATCH/fake.rb" >"$RIG/rigor"

lab() { # MODE ARGS... -> $OUT, $RC
  printf '%s\n' "$1" >"$SCRATCH/mode"
  shift
  OUT=$(BUG_REPLAY_CLONES=$CLONES ITA=$SCRATCH/ita ruby "$LAB/measure.rb" "$@" 2>"$SCRATCH/err.txt")
  RC=$?
}
want() { # NAME RC [TEXT the output or the error must hold]
  if [[ $RC -ne $2 ]]; then
    fail "$1: exit $RC, expected $2: $(tail -2 "$SCRATCH/err.txt")"
  elif [[ -n ${3:-} && "$OUT$(cat "$SCRATCH/err.txt")" != *"$3"* ]]; then
    fail "$1: no '$3' in: $OUT $(tail -2 "$SCRATCH/err.txt")"
  else
    pass "$1"
  fi
}
cells() { cut -f"$1" "$LAB/measured/planted.tsv" | tail -n +2 | cut -d' ' -f1 | paste -sd, -; }
is() { if [[ $2 == "$3" ]]; then pass "$1"; else fail "$1: $2, expected $3"; fi; }

lab '' planted
want 'itaruby alone is the default' 0
is 'only the itaruby column exists' "$(head -1 "$LAB/measured/planted.tsv" | cut -f4-)" ita
is 'hits and misses of itaruby' "$(cells 4)" HIT,HIT,MISS
lab '' table
want 'an unmeasured column prints -, never 0' 0 '| brew | 3 | 2 | - | - | - |'
lab '' planted --jobs 2 --compare
want 'the same checker compares equal, on two copies' 0 'same as measured/'

cp "$LAB/measured/planted.tsv" "$SCRATCH/before.tsv"
lab blind planted --compare
want 'a lost hit is accused by name' 3 'NO LONGER SEEN: m-02 method b.rb:2'
lab sharp planted --compare
want 'a new hit is told by name' 3 'now seen: m-03 method b.rb:1'
if [[ $OUT == *m-01* ]]; then fail 'an unchanged defect was named'; else pass 'an unchanged defect is not named'; fi
if cmp -s "$SCRATCH/before.tsv" "$LAB/measured/planted.tsv"; then pass '--compare writes nothing'; else fail '--compare wrote measured/'; fi
lab '' planted --pick 1 --compare
want '--pick compares a part' 0 'same as measured/'
lab '' planted --pick 1
want '--pick never records' 1 '--pick needs --compare'

for bad in crash garbage broken elsewhere; do
  lab "$bad" planted --tools rigor
  want "rigor $bad is an error, not silence" 1 'measure: rigor'
done
lab crash planted --tools sorbet
want 'a crashed sorbet is an error, not silence' 1 'measure: sorbet'
if cmp -s "$SCRATCH/before.tsv" "$LAB/measured/planted.tsv"; then pass 'a failed run records nothing'; else fail 'a failed run wrote measured/'; fi

lab '' planted --tools sorbet,rigor,rigor_siggen
want 'the other tools run when named' 0
is 'sorbet column' "$(cells 5)" HIT,HIT,MISS
is 'rigor column: absolute paths and two batches' "$(cells 6)" HIT,HIT,MISS
is 'rigor_siggen column' "$(cells 7)" HIT,HIT,MISS
is 'the itaruby column was kept' "$(cells 4)" HIT,HIT,MISS
if grep -q "$SCRATCH" "$LAB/measured/planted.tsv"; then fail 'a path of this machine was recorded'; else pass 'no path of this machine is recorded'; fi
is 'errors of the clean tree' "$(tail -n +2 "$LAB/measured/clean.tsv" | cut -f3 | paste -sd, -)" 1,1,1

# The normalization itself removed: the run must stop, never answer MISS.
cp "$LAB/measure.rb" "$SCRATCH/measure.rb"
ruby -e 's = File.read(ARGV[0]); s.sub!(".reduce(s.to_s) { |t, p| t.gsub(p, %q()) }".sub("%q()", "\x27\x27"), ".then { s.to_s }") or abort "stale mutant"; File.write(ARGV[0], s)' "$LAB/measure.rb" || fail 'mutant: the normalization line moved'
lab '' planted --tools rigor --compare
want 'mutant: without the path normalization the run stops' 1 'path outside the tree'
cp "$SCRATCH/measure.rb" "$LAB/measure.rb"

ruby -e 'l = File.readlines(ARGV[0]).map { |r| r.split("\t") }; l[2][5] = "-"; File.write(ARGV[0], l.map { |r| r.join("\t") }.join)' "$LAB/measured/planted.tsv"
lab '' table
want 'a partly measured column says of how many' 0 '| brew | 3 | 2 | 2 | 1 of 2 | 2 |'

cp "$LAB/mutations/brew.jsonl" "$SCRATCH/brew.jsonl"
ruby -e 's = File.read(ARGV[0]); File.write(ARGV[0], s.sub("one_bad", "one_baad"))' "$LAB/mutations/brew.jsonl"
lab '' planted --compare
want 'a swapped sample is refused' 1 'is not the recorded sample'
cp "$SCRATCH/brew.jsonl" "$LAB/mutations/brew.jsonl"

lab '' planted --tools rigor --use rigor=9.9.8 --compare
want 'a Rigor version without what it runs with is refused' 1 'reads X.Y.Z+rbsA.B.C'
cp -R "$CLONES/rigortype/9.9.9+rbs1+activesupport1" "$CLONES/rigortype/9.9.10+rbs1+activesupport1"
lab '' planted --tools rigor --use rigor=9.9.10+rbs1+activesupport1
want 'another version runs' 0
is 'and is written next to its column' "$(grep -c "^rigor	brew	9.9.10+rbs1+activesupport1	brew.yml$" "$LAB/measured/tools.tsv")" 1

# --- the gate: the base is a commit of the lab, the tree is what a PR brings
printf '# comment\nsample\tmutant\treason\n' >"$LAB/measured/drops.tsv"
ruby -rjson -rdigest -e '
  Dir.chdir(ARGV[0])
  text = File.read("mutations/brew.jsonl")
  File.write("mutations/samples.tsv", "sample\trepo\tmeasured\tsha256\nbrew\tbrew\t3\t#{Digest::SHA256.hexdigest(text)}\n")' "$LAB"
lab '' planted
printf 'clones/\nerr.txt\nmode\n' >"$SCRATCH/.gitignore"
git -C "$SCRATCH" init -q
commit() { git -C "$SCRATCH" add . && git -C "$SCRATCH" -c user.email=t@t -c user.name=t commit -q --allow-empty -m "$1"; }
commit base
git -C "$SCRATCH" tag base
back() { git -C "$SCRATCH" checkout -q -f base -- . && git -C "$SCRATCH" clean -fdq scripts; }
because() { printf '%s\n' "$1" >>"$LAB/measured/drops.tsv"; }
shrink() { # leaves m-02 out of the sample, its row and its count with it
  printf 'm-02\tno longer wanted\n' >>"$LAB/mutations/brew-excluded.tsv"
  ruby -e 'f = ARGV[0] + "/mutations/samples.tsv"; File.write(f, File.read(f).sub("\t3\t", "\t2\t")); f = ARGV[0] + "/measured/planted.tsv"; File.write(f, File.readlines(f).grep_v(/^m-02/).join)' "$LAB"
}

lab '' gate --base base --jobs 2
want 'gate: the same result is green' 0 '## Ruler: green'
lab blind gate --base base --out "$SCRATCH/clones/out"
want 'gate: a drop without a reason is red, by name' 3 'DROPPED: brew m-02 `b.rb:2`'
is 'gate: --out holds the table just measured' "$(tail -n +2 "$SCRATCH/clones/out/planted.tsv" | cut -f4 | cut -d' ' -f1 | paste -sd, -)" HIT,MISS,MISS
lab blind planted
lab blind gate --base base
want 'gate: writing the table again does not hide the drop' 3 'DROPPED: brew m-02'
if [[ $OUT == *'TABLE NOT UPDATED'* ]]; then fail 'gate: the table was updated and is called stale'; else pass 'gate: and the table itself is accepted'; fi
because $'brew\tm-02\tsilence is right here, for the test'
lab blind gate --base base
want 'gate: a drop with its reason is green and shows it' 0 'Reason: silence is right here, for the test'
lab '' planted
lab '' gate --base base
want 'gate: a reason for a defect that is seen is red' 3 'REASON LEFT OVER: brew m-02'
back
for row in $'brew\tm-02\t' $'brew\tm-02\t  ' $'brew\tm-02' $'brew\t*\tall of them' $'*\tm-02\tany sample'; do
  lab blind planted
  because "$row"
  lab blind gate --base base
  want "gate: no blank reason and no wildcard: $(printf '%s' "$row" | tr '\t' '|')" 3 'DROPPED: brew m-02'
  back
done
because $'brew\tm-77\tno such defect'
lab '' gate --base base
want 'gate: a reason for nothing is red' 3 'REASON FOR NOTHING: there is no brew m-77'
back
shrink
lab '' gate --base base
want 'gate: a seen defect that left the sample is a drop' 3 'm-02 `b.rb:2`: was `HIT E0101 two_bad`, left the sample'
because $'brew\tm-02\tit does not raise after all'
lab '' gate --base base
want 'gate: and passes with its reason' 0 'Reason: it does not raise after all'
commit shrunk
lab '' gate --base HEAD
want 'gate: that reason may stay once the base has it' 0 'Ruler: green'
back
ruby -rdigest -e 'Dir.chdir(ARGV[0]); f = "mutations/brew.jsonl"; t = File.read(f).sub("\"two_bad\"", "\"too_bad\""); File.write(f, t); s = File.read("mutations/samples.tsv"); File.write("mutations/samples.tsv", s.sub(/\h{64}/, Digest::SHA256.hexdigest(t)))' "$LAB"
lab '' planted
lab '' gate --base base
want 'gate: another defect under the same name is a drop' 3 'brew m-02 `b.rb:2`: was `HIT E0101 two_bad`, left the sample'
back
lab sharp gate --base base
want 'gate: a gain without its table is red and says the command' 3 'measure.rb planted --jobs 3'
if [[ $OUT == *DROPPED* ]]; then fail 'gate: a gain was called a drop'; else pass 'gate: a gain is no drop'; fi
lab sharp planted
lab sharp gate --base base
want 'gate: a gain with its table is green, without a reason' 0 'now seen: brew m-03'
back
lab '' gate --base no-such-rev
want 'gate: an unreadable base is an error' 1 'the base no-such-rev cannot be read'
lab '' gate
want 'gate: no base is an error' 1 'gate needs --base'
lab crash gate --base base
want 'gate: a crashed itaruby is an error, never a column of MISS' 1 'measure: ita exited'
git -C "$SCRATCH" checkout -q -b broken base
git -C "$SCRATCH" rm -q --cached scripts/bug-replay/measured/planted.tsv
git -C "$SCRATCH" -c user.email=t@t -c user.name=t commit -qm 'no table'
lab '' gate --base broken
want 'gate: a base without its table is an error, not "no drop"' 1 'has no planted table'
back
ruby -e 'f = ARGV[0] + "/measured/planted.tsv"; File.write(f, File.read(f).sub("\tita", "\tother"))' "$LAB"
commit 'unread table'
git -C "$SCRATCH" tag unread
back
ruby -e 'f = ARGV[0] + "/measured/planted.tsv"; File.write(f, File.readlines(f).grep_v(/^m-02/).join)' "$LAB"
commit 'a row short'
back
lab blind gate --base HEAD
want 'gate: a base table with a defect missing is an error, not a drop nobody sees' 1 'has an unread planted.tsv'
back
lab '' gate --base unread
want 'gate: a base table without itaruby is an error' 1 'has an unread planted.tsv'
back
ruby -rdigest -e '
  Dir.chdir(ARGV[0])
  t = File.read("mutations/brew.jsonl")
  File.write("mutations/new.jsonl", t)
  File.write("mutations/new-excluded.tsv", File.read("mutations/brew-excluded.tsv"))
  File.write("mutations/samples.tsv", "new\tbrew\t3\t#{Digest::SHA256.hexdigest(t)}\n", mode: "a")' "$LAB"
lab '' planted
lab '' gate --base base
want 'gate: a sample the base does not have is a first measurement, by name' 0 'first measurement: new, 3 defects'

# The shipped files.
if out=$(ruby -r "$HERE/measure.rb" -e '
  manifest.each { |r| s = sample(r["sample"]); t = measured(s.file); abort "#{s.file} has other columns" unless t[0] == %w[mutant family site] + TOOLS
    abort "#{s.file} is not its sample" unless t.drop(1).map { |c| c.first(3) } == s.keys
    TOOLS.drop(1).each { |tool| tool_row(tool, s) or abort "no version for #{tool} #{s.id}" }
    abort "unread cell in #{s.file}" unless t.drop(1).all? { |c| c.size == t[0].size && c.drop(3).all? { |x| x.match?(/\A(-|MISS|HIT .+|ELSEWHERE .+)\z/) } } }
  puts "#{manifest.size} samples"' 2>&1); then pass "shipped: $out, each with its cells and versions"; else fail "shipped: $out"; fi

# A sample can be drawn again only with the Ruby and the Prism that drew it.
TREES=${BUG_REPLAY_CLONES:-$HOME/.local/share/itaruby/bug-replay}
while IFS=$'\t' read -r id repo seed ruby prism skip _; do
  [[ $id == sample ]] && continue
  root=$TREES/measure-worktrees/$repo-copy0
  [[ $repo == brew ]] && root=$root/Library/Homebrew
  pin=$(grep "^$repo " "$HERE/../public-corpora.txt" | cut -d' ' -f3)
  if [[ ! $pin =~ ^[0-9a-f]{40}$ ]]; then
    fail "redraw of $id: no pin for $repo in public-corpora.txt"
    continue
  fi
  if [[ $(ruby -e 'print RUBY_VERSION') != "$ruby" ]] || ! ruby -e 'gem "prism", ARGV[0]' "$prism" 2>/dev/null ||
    [[ $(git -C "$root" rev-parse HEAD 2>/dev/null) != "$pin" ]]; then
    echo "SKIP redraw of $id: needs Ruby $ruby, prism $prism and the pinned tree"
    continue
  fi
  args=(--seed "$seed")
  [[ $skip != - ]] && args+=(--skip "$skip")
  PRISM=$prism ruby -e 'gem "prism", ENV.fetch("PRISM"); load ARGV.shift' "$HERE/mutate.rb" draw "$root" "${args[@]}" >"$SCRATCH/redraw.jsonl" 2>/dev/null
  if cmp -s "$SCRATCH/redraw.jsonl" "$HERE/mutations/$id.jsonl"; then pass "$id is the draw its versions give"; else fail "$id is not the draw its versions give"; fi
done <"$HERE/mutations/samples.tsv"

if [[ $FAILED -eq 0 ]]; then echo "RULER: PASS (scratch kept at $SCRATCH)"; else echo "RULER: FAIL (scratch kept at $SCRATCH)"; fi
exit "$FAILED"
