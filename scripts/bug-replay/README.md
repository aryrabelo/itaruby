# bug-replay — the "before production" benchmark

Main-branch snapshots only show the bugs that survived to main: dead paths.
What a type checker is actually for is catching the regression at PR time,
before production. There is no Ruby equivalent of a real-bug replay
benchmark; the scripts in this directory build the first one and judge `ita`
on it two-sidedly, head-to-head with Sorbet.

## The pipeline

```
git history (public repo clone)
        │  mine.rb      — walk `git log -p`, emit bug/fix PAIRS (JSONL)
        ▼
candidates/<id>.jsonl          one record per type-shaped bug fix:
        │                      {id, fix_sha, parent_sha, subject, files,
        │                       hunks[{path, old_start, new_start,
        │                              removed[], added[]}], signal,
        │                              also:[dropped fix_sha]}
        │  replay.sh    — worktree both revisions, check both, judge
        ▼
results/<id>.jsonl             one line per record judged:
                               record + {"ita": {...}, "srb": {...}}
```

The `candidates/*.jsonl` records embed short verbatim diff hunks from
the mined repos — [`candidates/NOTICE.md`](candidates/NOTICE.md) states
each repo's license and the per-record sha+path attribution.

`judge.rb` classifies each pair against one tool's diagnostics at both
revisions:

| label | meaning |
|---|---|
| HIT | a diagnostic on a touched file at the buggy parent is GONE at the fix — the checker saw the regression and the fix silenced it |
| MISS | silent on both sides — a false negative. Acceptable under Invariant #1 (silence is always acceptable), but it is exactly the recall this benchmark measures |
| NOISE | a diagnostic at the FIX the parent did not have — a potential false positive on freshly fixed code. Printed loudly (`*** NOISE`) and this is the headline of any report: a wrong diagnostic is the one thing this project must never do |
| UNRELATED | diagnostics present at the parent, unchanged at the fix — the tool fires, but not on this bug |
| HIT? | a HIT whose silenced diagnostic's family does not match the commit subject's failure vocabulary (`class_match=false`, e.g. subject says ArgumentError but the silenced diagnostic is E0104) — the label itself stays HIT; replay summaries count it in a separate `HIT?` column and print `*** HIT?` per record |

"Same diagnostic" for pairing means same code+message (`ita`) or same message
(`srb tc`), matched nearest-line-first, so a chronic diagnostic whose line
drifted is never mistaken for a silenced one. Whether the parent diagnostic
landed on the fixed line ±3 is recorded separately (`line_match`) — the
"ideally" of the spec, never part of the label. `class_match` is the same
kind of annotation: subject failure vocabulary (NoMethodError/NameError →
E0101/E0104, ArgumentError/wrong arity → E0102/E0103) checked against the
silenced diagnostic's code, `HIT?` in the summary when it does not match.

Precedence when several apply: NOISE > HIT > UNRELATED > MISS, and the
per-file detail keeps the silenced evidence visible under a NOISE label.

## Why this is the metric

The launch bar ("beat Sorbet on true errors found on a main snapshot") is a
dead-path metric. A pair benchmark measures the thing that matters: at the
parent revision the checker SHOULD scream (the bug is real, it became a fix),
and at the fix revision it MUST be silent — on that file, for that
diagnostic. HIT rate is recall on real bugs; NOISE rate is the false-positive
floor; both are measured on the same pairs, and `srb tc` runs on the same
pairs when the repo carries a `sorbet/` directory.

## Usage

```sh
# 1. clones (blob:none keeps it sane; worktrees fetch blobs lazily)
git clone --filter=blob:none https://github.com/rails/rails \
  ~/Sites/temp-files/bug-replay-corpora/rails
#    ... same for mastodon/mastodon, discourse/discourse

# 2. mine (300 candidates per repo, newest first; --signal narrows, e.g. --signal message)
ruby scripts/bug-replay/mine.rb ~/Sites/temp-files/bug-replay-corpora/rails rails

# 3. replay the newest 40 per repo (ita), srb on the same pairs when present
./scripts/bug-replay/replay.sh --limit 40

# prove the instruments (judge + miner), synthetic only
./scripts/bug-replay/selftest.sh
```

`replay.sh` exits 0 when at least one repo was judged, 1 on a hard failure,
and 2 when every repo was SKIPped (clone or candidates absent — each named on
its own SKIP line), mirroring `gauntlet-gates.sh`. Worktrees live under
`~/Sites/temp-files/bug-replay-worktrees/<id>/<sha>` and are reused when
present; they are never deleted unless `--cleanup-worktrees` is passed (and
then only once every selected record that uses the sha is done). The build is
part of the run: replay.sh runs `cargo build --release` and checks the exit
code before any capture, because evidence from the binary proves the binary.

## The ruler: itaruby, Sorbet and Rigor on fixed samples

`replay.sh` judges the newest N candidates. This measurement judges fixed,
versioned sets, and any "itaruby vs Sorbet" or "itaruby vs Rigor" number must
come from it. The files hold one cell per defect and tool, and one command
prints the score, so nobody copies a number by hand.

### Score

`measure.rb table` prints it from the files; `measure.rb table --readme`
rewrites this block, and the selftest fails when the two differ.

<!-- score:begin -->

Planted defects seen:

| sample | defects | itaruby | Sorbet | Rigor | Rigor + sig-gen |
|---|---:|---:|---:|---:|---:|
| brew | 203 | 56 | 174 | 7 | 20 |
| brew-2 | 210 | 51 | 190 | 6 | 20 |
| mastodon | 177 | 49 | 99 | 7 | 7 |
| zammad | 170 | 47 | 98 | 5 | 8 |

The same by family, all samples:

| family | defects | itaruby | Sorbet | Rigor | Rigor + sig-gen |
|---|---:|---:|---:|---:|---:|
| method | 119 | 3 | 84 | 16 | 25 |
| constant | 119 | 113 | 115 | 0 | 0 |
| arg_drop | 118 | 49 | 108 | 1 | 11 |
| arg_extra | 117 | 38 | 91 | 1 | 10 |
| literal_core | 118 | 0 | 65 | 1 | 1 |
| literal_sig | 59 | 0 | 59 | 0 | 0 |
| nil_guard | 110 | 0 | 39 | 6 | 8 |

Errors on the clean tree, and what reading them said:

| project | tool | errors | read | false | true | undecided |
|---|---:|---:|---:|---:|---:|---:|
| brew | itaruby | 5 | 5 | 5 | 0 | 0 |
| brew | Sorbet | 4 | 4 | 4 | 0 | 0 |
| brew | Rigor | 531 | 40 | 37 | 0 | 3 |
| brew | Rigor + sig-gen | 613 | 0 | - | - | - |
| mastodon | itaruby | 0 | 0 | 0 | 0 | 0 |
| mastodon | Sorbet | 14694 | 20 | 20 | 0 | 0 |
| mastodon | Rigor | 22 | 22 | 20 | 2 | 0 |
| mastodon | Rigor + sig-gen | 32 | 32 | 30 | 2 | 0 |
| zammad | itaruby | 17 | 17 | 13 | 4 | 0 |
| zammad | Sorbet | 18175 | 20 | 20 | 0 | 0 |
| zammad | Rigor | 153 | 40 | 28 | 7 | 5 |
| zammad | Rigor + sig-gen | 199 | 30 | 25 | 3 | 2 |

Real bugs seen, before their fix:

| repo | bugs | itaruby | Sorbet | Rigor |
|---|---:|---:|---:|---:|
| brew | 64 | 0 | 0 | 0 of 16 |
| rails | 10 | 0 | - | 0 |
| mastodon | 12 | 2 | - | 0 |
| discourse | 9 | 1 | - | 0 |

<!-- score:end -->

A cell is `-` when nobody measured it: it is never a miss. "0 of 16" means
that only 16 rows were measured.

What stands behind each column (`measured/tools.tsv` has the version and the
configuration of Sorbet and Rigor, per sample):

- **itaruby**: the checker of the commit you are reading, which CI job `ruler`
  holds to these cells. Its clean-tree errors come from `scripts/public-baseline/`.
- **Sorbet** 0.6.13544, the version brew pins. On brew it runs as brew runs it,
  with its config, sigils and RBIs. On mastodon and zammad, which do not use
  Sorbet, it runs with `--typed=true app lib` and no `sorbet/` directory: no
  RBI for Rails or for any gem. That is what gives 14694 and 18175 errors, and
  it is not how a project that adopts Sorbet runs it.
- **Rigor** 0.5.1 with rbs 4.4.1 and activesupport 8.1.4.1, which its Rails
  plugins need to load, configured by what `rigor init` writes and
  suggests for each project, every suggested plugin on (`rigor/*.yml`). The
  version its release locks, rbs 4.2.0, was measured on the clean trees only:
  545 errors instead of 531 on brew, 23 instead of 22 on mastodon, 154 instead
  of 153 on zammad; two of the errors read as false below go away with it.
- **Rigor + sig-gen**: the same after one `rigor sig-gen --write` on the clean
  tree.

No gem of the projects was installed, for any tool. Rigor and Sorbet can see
more, and be wrong less, with them.

### Run it again

```sh
cargo build --release --locked --target-dir target
R=scripts/bug-replay/measure.rb
ruby $R planted --compare --jobs 3     # itaruby on the four samples: names each defect that changed, exit 3
ruby $R planted --jobs 3               # the same, and records it
ruby $R table --since origin/main      # before and after, ready for a pull request
ruby $R real                           # itaruby on the real bugs
ruby $R planted --tools sorbet,rigor   # the others run only when named
ruby scripts/bug-replay/why.rb         # writes silence.tsv, from planted.tsv
```

Clones go to `~/.local/share/itaruby/bug-replay/<id>`: brew, mastodon and
zammad for `planted` (the pinned commit is enough), and brew, rails, mastodon
and discourse with their history (`git clone --filter=blob:none`) for `real`.
Ruby >= 3.4 for `mutate.rb` and `why.rb`; Rosetta on Apple silicon for the
Sorbet column of `real`, because the versions brew pinned until 2024 are
x86_64 only.

**Another version of Sorbet or Rigor**: `ruby $R planted --tools rigor --use
rigor=0.6.0+rbs4.5.0+activesupport8.1.4.1` installs it apart, measures
every sample and replaces the cells and the version recorded for that tool; the
old ones stay in git only. With `--compare` it writes nothing and shows what
would change.
A new configuration is an edit of `rigor/<project>.yml` followed by the same
run. The verdicts of `clean-read.tsv` are about the version read: read again
after a change.

### The gate

CI runs `measure.rb gate --base HEAD^1` on every pull request and on `main`
(job `ruler` of `gauntlet.yml`), itaruby alone. It compares defect by defect:

- **A drop** is a defect that is a HIT in the table of `main` and is not one
  now, or is no longer in the sample. It is red until `measured/drops.tsv` has a
  line for that defect: sample, mutant and the reason. Silence can be the right
  answer, because the first rule of this project prefers a missed bug to an
  accusation of correct code; the line says that somebody looked. There is no
  wildcard. The table of `main` is the base, so writing the table again does not
  hide a drop.
- **A reason for a defect that is seen** is red: an old reason would cover the
  next drop.
- **A gain, or another text**, needs no reason, but the recorded table must be
  the measured one: run `ruby scripts/bug-replay/measure.rb planted --jobs 3`,
  or take the table from the job's `ruler` artifact.
- An itaruby that breaks, or a base that cannot be read, is an error and never
  a column of misses.

Clean-tree errors and real bugs are not judged here; the first are the `public`
job's.

### The files

- `samples/<id>.tsv` — every drawn pair, read and judged BEFORE any checker
  ran: `bug` (Ruby raises NoMethodError, NameError, ArgumentError or
  TypeError) with the faulty line, or `excluded` with the reason. `sample.rb`
  holds the seed. Renames are not eligible: of 20 mastodon `rename` records
  read, 1 was a bug.
- `mutations/<sample>.jsonl` — planted defects, up to 30 per family, drawn by
  `mutate.rb` from a pinned tree; `<sample>-excluded.tsv` holds the ones left
  out and why. `samples.tsv` has the seed, the versions that drew each sample
  and its sha256; `measure.rb` refuses any other file.
- `measured/planted.tsv` (brew) and `measured/planted-<sample>.tsv`,
  `measured/real.tsv`, `measured/noise.tsv` — one row per defect or pair.
- `measured/clean.tsv` and `measured/clean-read.tsv` — errors of Sorbet and
  Rigor on the clean trees, and the verdict on each error that was read.
- `measured/real-silence.tsv` is written by hand: `nil` and `require` by
  family, the rest by reading each site with the probe of `why.rb`.

The brew pairs were mined with `mine.rb <clone> brew --signal message,body
--since 2021-01-01`.

**A sample is never drawn again to measure.** The draw depends on the Ruby and
on the prism gem that run `mutate.rb`, not only on the tree and the seed. With
seed 424242, Ruby 3.4.2 and Ruby 4.0.10 draw two samples of brew that share 158
of 210 defects, and Ruby 3.4.2 with prism 2.3.0 instead of 1.2.0 draws another
`method` family from the first seed. Two pull requests once reported 54 and 51
of 210 on "the second sample", and both were right about different samples.
The selftest draws a sample again only with the versions that drew it.

### What it does not prove

- **No planted defect was executed inside its project.** That its line raises
  follows from the family's rule, which the selftest executes on a fixture. The
  defects of brew, mastodon and zammad were also read one by one before any
  checker ran; the 210 of brew-2 were not, so a few of them may not raise. One is known:
  `nil_guard-10`, where `String#sub` never returns nil. It stays, because the
  tools had already run when it was read, and no tool reports it.
- **Planted defects are not the bugs people write.** Equal parts per family is
  a choice, so a total says how a tool does on this mix, not how many bugs it
  would stop. `literal_sig` is defined by a `sig`, which favours Sorbet, and it
  raises only where sorbet-runtime is on (brew: developers and its own tests).
- **The real pairs favour itaruby and Rigor over Sorbet.** brew runs Sorbet in
  CI, so a bug Sorbet reports rarely reaches `main`: brew's history is what
  Sorbet let through.
- **The constant hits of itaruby are cheap.** They are E0104 warnings, which it
  also gives on constants of gems that do exist: 15 of 15 read on mastodon and
  15 of 15 on zammad were false. The table of clean trees counts errors only,
  so it does not show them. The mastodon hit `HttpLog` is one too.
- **A `false` verdict is one reader's.** Most errors of the big sets were not
  read ("read" against "errors"), and the ones read were drawn. For Rigor, 10 of
  the 28 false on zammad and 2 of the 20 on mastodon are a second report of a
  nil that already fails on an earlier line.
- **Rigor's real column misses one thing it saw.** On mastodon `991796172a` it
  describes the bug exactly, 5 lines below the site; the rule is 3 lines, so
  the cell is ELSEWHERE and not a hit. itaruby says nothing there. 47 of the 95
  pairs were measured with Rigor (all of mastodon, discourse and rails, and the
  `nil` family of brew), on the files each fix touched; the rest is `-`. That
  column is imported: `measure.rb real` does not run Rigor.
- **Rigor's cells come from batches**, at most one defect per file, because one
  run takes minutes. Defects run alone gave the same answer in the 25 cases
  tried.
- **No time is compared here.** `measure.rb time` measures itaruby and Sorbet
  on brew: on 2026-12-26, median of 10 on an Apple M5 at load 3, itaruby
  `51e3cd9` took 0.99 s and Sorbet 0.28 s.

### Why itaruby is silent

On the 147 planted defects of the first brew sample it missed
(`measured/silence.tsv`, written by `why.rb`):

| misses | reason |
|---:|---|
| 64 | receiver unknown: project method with no inferred return 17, method parameter 15, other expression 12, block parameter 13, unresolved constant 3, instance variable 2, core return 2 |
| 27 | nil: no nilability diagnostic (26 of the 27 receivers are unknown too) |
| 22 | core class kept open, because brew reopens it or a gem may |
| 20 | project class kept open: class-body block 11, class-body call 4, eval/send 4, abstract raise 1 |
| 9 | gem: declared without methods 5, ancestor unresolved 4 |
| 5 | receiver known, no judgment: brew's sigs are inert |

On the 92 real bugs it missed (`measured/real-silence.tsv`): load order 33
(the constant exists, its file was not required), nil 32, a value that is not
a literal 7, receiver unknown 11, other 9.

## Adding a signal

Signals live in `mine.rb` in priority order — `message` (commit subject or
merged-PR title matches the Ruby failure vocabulary), `rescue-removal` (the
diff removes a `rescue NoMethodError|NameError|ArgumentError`),
`single-token-edit` (a line whose ONLY change is a method-name rename or one
positional argument added/removed). `--signal <list>` (comma-separated) mines
only the named signals; the default stays all signals. Records with identical
(path, removed, added) hunk sets — a merged PR yields both its merge commit
and its PR tip — are deduped to one: the descriptive (non-`Merge`-subject)
record wins, else the newest, and the dropped `fix_sha` is recorded under
`also` in the kept record. To add one:
1. Add a detector over the already-parsed commit (`c[:files]`, `c[:hunks]`)
   in `process_commit`, below the existing ones — a hunk predicate or a
   subject regex, nothing else.
2. Extend the `signal =` priority chain.
3. Add the new shape to `selftest.sh`'s miner section (one commit that fires
   it, one negative control that must stay silent) — two-sided proof lives
   next to the instrument, never only in a PR message.

Production scope is `app/ lib/` plus the Rails gem dirs, with `test/` and
`spec/` excluded by pathspec AND re-filtered per path — a test fix is not a
production bug.

## Validating a pair (human step)

For every HIT and every NOISE, a human validates by reading the code:

1. Open `results/<id>.jsonl`, find the record (`fix_sha`, `subject`).
2. `git -C <clone> worktree add --detach /tmp-work <fix_sha>` — or read the
   diff: `git -C <clone> show <fix_sha> -- <path>`.
3. For a HIT: confirm the removed lines really contained the bug the
   diagnostic describes (wrong method, wrong arity, missing constant), i.e.
   the parent-side diagnostic was a TRUE positive.
4. For a NOISE: read the flagged line at the FIX revision. If the code is
   actually correct, the diagnostic is a false positive on fixed code — the
   finding this project cares most about; file it against the checker, do
   not tune this harness to hide it.

This harness only collects and classifies; it never declares a HIT
"confirmed". Human reading is the proof.

## Honest limitations

- Message-based mining has recall bias toward well-described commits.
  Squash-merge repos with rich PR titles mine well; repos with "fix" subjects
  only contribute through the structural signals (rescue-removal, rename).
- Silence at the fix is necessary but not sufficient: a HIT can be a
  diagnostic that disappeared for unrelated reasons (the file moved, the
  class became dynamic). The record carries the diff to check exactly that.
- `signal: "single-token-edit"` pairs are heuristic: a rename-shaped diff may be a
  refactor, not a bug fix. The replay judgment sorts it out (most such pairs
  land MISS/UNRELATED, which costs budget, not correctness).
- Pathspec scope decides everything: a bug fixed in a directory outside the
  production scope is invisible to this benchmark.
- `srb tc --typed true` judges a Sorbet world (`sorbet/` RBIs) that the
  repo's own bundle provides; a missing-install worktree can produce srb
  errors unrelated to the pair — those records carry `srb_status` and are
  excluded from the head-to-head rather than counted.
- Mining caps (300 candidates/repo, hunk/line/file truncation flags in each
  record) bound record size; truncated records say so in-band.
