# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]
### Fixed
- `ita check` on one file or directory of a project reads the whole project
  (the nearest directory with a `Gemfile`, `Gemfile.lock` or `.git`) and
  reports only what was asked. A path git ignores is still read alone, and
  stderr says so. Before, a file checked alone missed the misspelled call and
  reported the project's own constants as unresolved.
- `ita definition` and `ita hover` find a definition in another directory of
  the project. They answered `unknown`.
- `ita check --format=agent` shows every diagnostic. It printed "0 constraint
  finding(s)" and exited 1 when the only error was not a contradiction. The
  summary line now counts errors and warnings, so its text changed.
- A constant is no longer offered as a suggestion when the project was not
  read.
- `ita server` follows files that change outside the editor, such as a branch
  switch or an agent writing to disk. An error in an open file goes away, or
  appears, when the file that causes it changes. RBI files and `Gemfile.lock`
  are read again too. The editor has to support registering for file events.
- Closing a file without saving no longer leaves its unsaved text in the
  server.
- Reopening a module Ruby ships (`module Enumerable; def compact_blank`) no
  longer reports its own methods as unknown on the classes that include or
  extend it. `Bag.new.to_a` was a false E0101 there; the same held for
  `Comparable`, `Math`, `FileUtils` and the other core and stdlib modules.

### Changed
- `scripts/bug-replay/measure.rb` measures itaruby, Sorbet and Rigor on four
  versioned samples of planted defects (brew twice, mastodon, zammad). Only
  itaruby runs unless another tool is named, `--compare` names every defect
  that changed, and `table --since REV` prints the before and after for a pull
  request. The README said the draw of a sample depends only on the tree and
  the seed; it also depends on the Ruby and the prism gem, so the samples are
  now files that are never drawn again.
- CI job `ruler` plants those 760 defects on every pull request. A defect that
  `main` sees and the change does not is red until `measured/drops.tsv` says why.
- Sorbet `sig` contracts of classes stay checked in projects whose specs
  call `config.include M` (or `extend`/`prepend`) inside `RSpec.configure`,
  or call `extend` on a bare `Object.new`, `Class.new` or `Module.new`.
  One such call with a module itaruby cannot read used to switch off every
  contract in the project; now it only switches off the instance contracts
  of modules, which the added module can shadow.

### Added
- `ita check --trust-sigs`, off by default, keeps checking Sorbet `sig`s,
  `T.let` and props in a project where sorbet-runtime is not proven to
  enforce them (Homebrew/brew replaces `sig` with an empty method), or where
  a redefinition nobody can enumerate would silence them all.
  E0103 and E0109 then end in "(declared type; the runtime is not proven to
  enforce it)", because the program may still run. A `sig` marked
  `.checked(:never)` or `.checked(:tests)`, or one whose method the project
  redefines by name, stays unchecked.
- `ita check --format=json` adds `suggestion` and `defined_at` (`path`,
  `line`, `column`) when it knows them. No other field changed.
- `.itaignore`, in `.gitignore` syntax, keeps a tree such as fixtures out of
  the project. Checked by its own path, that tree is read alone.
- `T::Struct`, `T::ImmutableStruct` and `T::InexactStruct` are checked the
  way sorbet-runtime runs them. `Pt.new(...)` reports E0103 for a literal
  that breaks its prop's type, for a keyword no prop has and for a required
  prop left out; `p.x = "s"` reports E0103 for a literal of the wrong type,
  and writing a `const` reports E0101. `Pt.new(x: 1).x` is typed, `nil`
  included when a nilable prop is left out. An instance from anywhere else
  is not typed, because `from_hash` and `with` validate nothing. A class
  stays unchecked when its props or constructor cannot be fully read (a
  conditional or computed prop, its own `initialize` or `new`, a reopening,
  a prop added from outside). None of these checks looks at the protected
  body of a `begin`/`rescue`.
- A call with the wrong number of arguments reports E0102 in two more cases:
  - the method is written in a class the checker otherwise leaves alone,
    because its body calls a macro (`option :color`). It stays silent when
    something in the project may replace the method: `memoize :h`, a second
    definition, `prepend`, `method_added`, `eval`, a macro of the project
    that defines it, a subclass that overrides it. A gem macro that replaces a method without naming it cannot be seen.
  - the call passes keywords (`hang(height: 1)` against
    `def hang(rope, height: 1)`). `**opts` and computed keys are not counted.
    A method that takes no keywords receives them as one more argument, as
    in Ruby.
- `values` on a `T::Enum` is an Array, so an unknown method on it reports
  E0101 where core receivers are checked.

### Changed
- `ita check` is about 3.7 times faster on Homebrew/brew (1.00 s to 0.27 s
  on an M5) and 1.7 to 2.6 times faster on rails, mastodon, discourse and
  zammad. The speed work itself changes no diagnostic.
  Inferring what a method returns parses that method instead of its whole
  file, Sorbet RBI files are shared instead of copied on each lookup, files
  are read and indexed on every core, and a slow file no longer holds up a
  fixed slice of the project.

### Fixed
- Core calls that Ruby accepts no longer report an error. itaruby does not
  know which Ruby a project runs, so what 3.3, 3.4 or 4.0 accepts is
  accepted. One call still reports E0102: `each_with_index(1)` without a
  block, whose enumerator raises as soon as it is walked. Fixed:
  - E0102 on `url.chomp("/")`, `s.upcase(:ascii)` (also `downcase` and
    `capitalize`), `hash.count(item)`, `7.inspect(2)`, and, from Ruby 4.0,
    `s.strip("-")` (also `lstrip` and `rstrip`).
  - E0101, in a project without a `Gemfile`, `Gemfile.lock` or gemspec, on
    `Array#rfind` (Ruby 4.0) and on what the standard library adds to core
    classes: `to_json`, `to_yaml`, `to_d`, `shellsplit`, `shelljoin`,
    `pretty_inspect`. These names stay silent even when no file requires the
    library.
  - E0107 on a value that receives `to_json` and a String method, when a
    class of the project also defines `to_json`.
- A method written in a `Class.new { ... }` or `instance_eval { ... }` block
  inside a method body is no longer taken for one of the class around it. It
  could replace the class's own method and make a correct call an E0102.
- `self` kept in a local inside a block that may run on another object
  (`me = self`) is no longer typed as the class around the block.
- Constants that exist only at runtime no longer report E0104 (issue #6).
  Homebrew/brew goes from 118 diagnostics to 6; zammad loses 25, mastodon 13
  and discourse 1, all false, and nothing is new on any public corpus. A
  misspelling beside each of these still warns, except the last:
  - RSpec's `stub_const("A::B", ...)` covers that exact path in the same
    file. A dynamic name, or a call on another receiver, covers nothing.
  - `REXML::*`, by exact path (rexml 3.4.4), when the project requires the
    file that defines it.
  - An unindented `A::B::C = ...` in an RBI file proves `A::B::C`, `A::B`
    and `A`, even when no file has a `module A::B` header.
  - `.rbi` files kept outside `sorbet/rbi` are read, minus the `--ignore`
    entries of `sorbet/config`. Only E0104 uses them.
  - `X.module_eval(source)` with a source that is not a literal can define
    anything under `X`, so an unknown constant there is not reported,
    misspelled or not.
- `nil&.m` no longer reports `m` as an undefined method for `nil`.
- The body of a `def` passed to a class-body call is now checked:
  `private def x`, `private_class_method def self.x`, `memoize def x`,
  `private memoize def x`. A visibility macro keeps the method's arity,
  signature and return type. Any other call may replace the method, so
  only its name is known.
- `h[k] ||= v`, `h[k] &&= v` and `h[k] += v` are now checked: receiver,
  arguments and value.
- Correct code those two gaps made look wrong no longer reports E0101: a
  call to a method defined by `private attr_reader :x`, `private memoize
  def x` or `Registry.add def x`, an instance variable that only a
  `private def` fills, and a local written inside `h[k] ||= (a = v)`.
- The body of `def X.m` written inside another class no longer reads `self`
  as that class: calling a class method of `X` there was a false E0101.
- `Builder::XmlMarkup`, `DidYouMean::SpellChecker`,
  `DiscourseAi::Tokenizer::OpenAiCl100kTokenizer` and three
  `Mysql2::Client` constants no longer warn as unresolved.
- More ways to define a class method from outside its class no longer make
  the call an undefined method (issue #6): `def X.method_missing`, a
  parenthesized receiver (`def (M::A).f`), `def X.m` inside a method body or
  a block, and `X.define_singleton_method(:m)`. In the last two forms only
  the name is known: arity and return type are not checked, and a `def X.m`
  in a method nobody calls also silences `X.m`.
- `attr_reader :x #: Integer` (also `attr_writer` and `attr_accessor`), the
  RBS inline attribute form, no longer reports E0105. The comment used to be
  read as the signature of the `def` on the next line. A malformed one
  (`#: Array[`) still warns, and the type is not checked.
- `def X.m` written outside the body of `X` (redmine's `def Diff.lcs`)
  now defines `m` on `X`, so calling it is no longer an undefined method
  (issue #6, FP-C). When `X` already had an `m`, neither body's arity,
  return type or signature is reported against.
- `class Module; include T::Sig` (or `Module.include(T::Sig)`) in a
  project that does not vendor sorbet-runtime no longer reports every
  class-body `sig { ... }` as E0101 (FP-MODTSIG, sorbet-parity probe
  `module_include_tsig`). The declared `T::Sig` stub has no methods, so
  the core-reopening consult found no literal `def sig`; it now answers
  `Inconclusive` for `sig` behind `T::Sig` (`sorbet_sig_mixin_answer`).
  Any other name, and `sig` on an instance, still accuses. New suite
  `module_include_tsig`, mutants CO-X6, CO-X7, CO-Z9.
- Reopening `Delayed::Worker` or `Net::SMTP` in a project whose
  `Gemfile.lock` names `delayed_job` or `net-smtp` no longer reports the
  gem's own methods as undefined (issue #6). Gems locked from a `GIT`
  section now count as locked, as `GEM` ones did; `PATH` gems are project
  code and still do not. `net-smtp` opens `Net::SMTP` only. Without the gem
  in the lock the reopened class is still checked. zammad's errors go
  53 -> 17; no line is new on any public corpus.
- `Pathname(...)` called from a class method or a module body is no longer
  an undefined method (issue #6, FP-I). Homebrew/brew's errors go 23 -> 5.
- W11 open-world evidence fails closed on an incomplete read (cubic
  review of #16/#17): a checked file the run could not read is no longer
  counted as loaded, a project or installed-gem walk that hits an
  unreadable entry is a gap (no RBI) or opens every core chain (RBI gem),
  an installed gem is read whole rather than only under `lib/`, an
  unknown-target refinement or eval in a gem with an RBI opens every
  chain, a gem reopening a core class to override `is_a?` makes declared
  types inexact, and only a `Gemfile.lock` with Bundler's shape (known
  sections, `PLATFORMS` and `DEPENDENCIES`) proves its gem list. New
  fixtures in `open_world_cli.rs`, mutants O40-O52.
- `CURATED_GEMS` gains the four names the hardened audit found through
  the `alias` keyword: debug 1.11.1 `bb` (`Kernel`), irb's
  `__original__load__IRB_use_loader__`/`__original__require__IRB_use_loader__`
  (`Object`), and sorbet's top-level `DelegateClass_without_rbi_generator`.
  Without them a project locking those versions could get a false E0101.
- A `sig` brace expression is a shape only when every member is
  `key: Type`: `returns({foo})`, recovered by prism from a syntax error,
  typed its consumer `Hash` and drew a false E0101; it is now `Unknown`
  (new mutant "W6 a malformed brace reads as a shape").
- Instruments: `audit-curated-gems.rb` now reports `instance_exec`, the
  `alias` keyword, receiver-qualified `eval`, a bare top-level mixin,
  Ruby executables under `exe/`, labels `class << self` bodies as
  singleton, and aborts on a Prism parse error (two-sided proof:
  `scripts/audit-curated-gems-selftest.sh`); `gen-stdlib-core-ext.rb`
  refuses a Ruby older than the inventory's 3.4.2 and detects a
  redefined `method_missing`/`respond_to_missing?` (regenerated
  inventory byte-identical); `open-world-mutants.sh` checks its
  backup/restore, rejects a run whose two test binaries did not both
  finish, and requires the named test's own failure to carry the
  diagnostic; the `T.unsafe` contracts mutant fails a typing assertion
  instead of an index panic. H6's E0109 arm is unreachable today (the
  return-contract check never reaches a def inside a class-body branch),
  now pinned by an expiring control instead of an untested claim.
- W11 lock evidence, cubic review of #19: a `Gemfile.lock` proves its
  gem list only with a source section's `  specs:` list (Bundler writes
  `GEM` / `  specs:` even for an empty Gemfile, measured on 2.6.2, 2.6.6
  and 4.0.20), every option a non-empty `key: value` (a blank PATH
  `remote:` no longer resolves to the project itself), `specs:` never an
  option, and every spec inside its section's `specs:` list. An installed
  gem's extensionless Ruby-shebang scripts are harvested like `.rb`
  files. New fixtures in `open_world_cli.rs`, mutants O53-O57.
- A `sig` tuple or shape keeps its `Array`/`Hash` category only when every
  member is a type sorbet-runtime builds: `{foo: T.any(Integer,)}` (which
  raises `ArgumentError` when the sig is evaluated) is now `Unknown`, at
  any depth, and Ruby's trailing comma (`{foo: Integer, }`, the same
  `FixedHash` at runtime) is now a shape instead of `Unknown`. Three new
  sorbet-contracts mutants.
- Instruments: `audit-curated-gems.rb` aborts on a missing or unreadable
  gem tree instead of reporting it clean, reads hidden files, and reports
  `extend` on a chain receiver on its singleton surface; its selftest
  checks the generator's exit status (guarded by a stand-in crashing
  generator) and exits 2 without Ruby >= 3.4.2, which the gauntlet
  reports as a SKIP (incomplete run) instead of a failure. The `clean`
  audit fixture now loads under MRI. The H6 control states the measured
  boundary: a branch def's `sig` types its consumers, but the
  return-contract check never reaches the branch def's body.
- Test helper: `tapioca_closed_world_cli.rs`'s `lock()` lists every spec
  under `DEPENDENCIES`, as Bundler does for the fixtures' Gemfiles.
- Restore the open-world mutant controls on the W11 branch: O8 uses an
  unloaded extensionless script so ignored-file indexing cannot mask the
  removed harvest; O23 exercises a generic annotation ending in `.checked`
  so the recognized `returns`/`void` shortcut cannot bypass its control.
  The checker behavior and both source mutations are unchanged.
- State the closing claim as individual observations present in the sealed
  report, including the explicit corpus skips. Remove the unmeasured claim
  about a corpus's absence on every machine; evidence and judge thresholds
  are unchanged.
- The gate digest now reads each public repository's verdict and counts
  from `public.txt`. The gauntlet transcript contains only an aggregate
  verdict, which previously hid all five passing baselined repositories
  behind the expected gitlab-foss no-baseline skip. The digest preserves
  that skip explicitly without changing any gate's verdict or threshold.
  The `public-summary` fixture and `public_summary_only` mutant prove the
  actual producer/consumer shape; private-corpus redaction is unchanged.
- Keep the closing claim separate from its historical judge notes. The
  paragraph-based extractor otherwise asks the evidence to substantiate
  prior failed experiments as well as the current gate run.
- A bare, unqualified top-level value-constant write in a client's
  `sorbet/rbi/**` (`XClient = T.let(T.unsafe(nil), T.nilable(Integer))`,
  no `::` anywhere in the LHS — planningalerts' real
  `sorbet/rbi/shims/elasticsearch_client.rbi`:
  `ElasticSearchClient = T.let(T.unsafe(nil),
  T.nilable(Elasticsearch::Client))`) was never read by any RBI channel:
  `rbi_declares` only matches a `class`/`module` header, and
  `rbi_qualified_const_declares` requires a `::` to split on, so it
  returned `false` immediately for a bare name — a reference to such a
  constant falsely warned `E0104` even though the shim genuinely
  declares it. Fix: `rbi.rs::scan_toplevel_const_write` (phase 1) unions
  bare value-constant-write candidates into the existing RBI locator
  map, and `index.rs::rbi_toplevel_const_declares` (phase 2) verifies
  via a real Prism parse (`FileDefs::toplevel_consts`, or a nested
  `class Object`/`module Kernel` write), wired into
  `check.rs::Checker::rbi_fallback_declares` beside the other direct RBI
  channels. Suppression-only (invariant #1): a hit silences `E0104` but
  the reference still types `Ty::Unknown`, never interned into
  `ProjectIndex`. Measured: planningalerts loses exactly its 3
  `ElasticSearchClient` E0104s; zero added diagnostics across rails,
  mastodon, discourse, and all 8 Sorbet corpora (serveme,
  planningalerts, morph, brew, ruby-lsp, tapioca, packwerk, spoom).

### Fixed
- A mixin written into a project reopening of `Class`, `Module`, `Object`,
  `Kernel` or `BasicObject` now reaches every class object (2026-10-19).
  Homebrew/brew's `class Module; include T::Sig` (`extend/module.rb`)
  left 1196 class-body `sig { ... }` calls as false E0101. The class-object
  track reads those mixins in MRO order and answers `Found` only for a
  name one of them literally defines. An open or unresolved mixin is
  skipped, never treated as unreadable, because the fail-closed variant
  silenced rails' whole class-object track through `include
  ActiveSupport::Tryable` and cost a true positive. Brew's baseline drops
  1240 -> 44 errors; no line is new on any public corpus. Five mutants
  (CO-X1..X5) in `scripts/class-object-flip-mutants.sh`, each accused by a
  named `singleton_track` test.

### Added
- Two public corpora, zammad/zammad (repo root) and Homebrew/brew
  (`Library/Homebrew`), join the public gate at pinned shas (2026-10-19).
  Baselines from the release binary at `295e213`: zammad 275 errors + 1072
  warnings, brew 1240 errors + 156 warnings. The ledger in
  `scripts/public-baseline/README.md` gives every family a verdict read at
  its sites: zammad carries 4 TRUE POSITIVES and 271 false positives in six
  named families, brew 1240 false positives in five (B1 `sig` on class
  bodies alone is 1196), confirmed by brew's own `sorbet tc` oracle. The
  vendored gems under `Library/Homebrew/vendor` stay walked and baselined.
  Dev ceilings on m5: zammad 2 s, brew 5 s; CI ceilings from the hosted
  public job.
- `scripts/public-corpora.txt` takes an optional `check=<relative path>`
  field: the gate points `ita check` at that directory inside the clone,
  keeps the clone-root normalization, and fails closed on a malformed or
  missing path. Proved two-sided in `scripts/public-gate-selftest.sh`
  (three cases, three gate mutants, two fetcher mutants).

### Removed
- corpus-c is retired (2026-10-21): it no longer exists, so no run can
  ever check it again. Its declaration (warning ceiling 170, four error
  hashes) and its measurement history left `scripts/corpus-baseline.txt`;
  no private corpus is declared any more. Gate d now prints one explicit
  `SKIP corpus diff — no corpora declared in scripts/corpus-baseline.txt`
  line instead of an empty section, without raising the run's `skipped`
  flag, so a full run still ends `RESULT: PASS`. Full proof is one
  `./scripts/dev gates` run on m5 over the public corpora. The
  gate-digest, gate-triage and gate-box fixtures keep `corpus-c` as a
  synthetic id.
- corpus-a and corpus-b are retired (2026-10-19): the only machine that
  held them is gone for good, so no run can ever check them again. Their
  declarations left `scripts/corpus-baseline.txt`, and the
  `scripts/dev anchor` and `scripts/dev prove` verbs (gates over ssh on
  that machine, and the union of both machines' proof) are deleted.
  corpus-c on m5 is the one private corpus; full proof is one
  `./scripts/dev gates` run there. The gate-digest and gate-triage
  fixtures now use the synthetic ids `corpus-c`/`corpus-x`.

### Added
- W5/W6/W7, Sorbet contracts (2026-10-21): E0103 on `T.let`/`T.cast`/
  `T.assert_type!`/`T.bind` with a literal breaking the type and on
  `T.must(nil)`/`T.must_because(nil)`; `T.let`/`T.cast`/`T.assert_type!`
  type an otherwise-Unknown value (so `T.cast(1, String).upcase` keeps
  its closed-world E0101), while `T.bind` and `T.unsafe` leave the value
  `Unknown`.
  `sig` now reads `T.all`, `T.class_of`, `T::Class`/`T::Module`/`T::Set`/
  `T::Range`/`T::Enumerable`/`T::Enumerator`/`T::Enumerator::Lazy`, tuples, shapes,
  `T.noreturn` and `T.type_alias`; sigs on `attr_reader`/`attr_writer`,
  `*rest`/`**kwrest`/`&blk` methods, `.on_failure`, and `X.new` against
  `initialize` are contracts. Removes 4 false E0104 on `T::Range`
  (serveme, planningalerts, morph); zero new diagnostics on the 8 Sorbet
  projects. `void` consumers stay silent (existing runtime control).
  Still silent (literal-only, category-level): tuple/shape element types,
  a constant argument against `T.class_of`, a non-literal `T.all`
  argument, and consumers of sig-only, tuple or `T::Set` returns
  (probes t_all_param, t_class_of_param/return, t_class_generic_return,
  t_set_return, t_tuple_param/return, t_shape_param).
- W11, Tapioca open world (2026-10-20): `ita check` reports E0101 on a
  core receiver (`sig { returns(Integer) }` then `.upcase`; a literal
  receiver) in a project WITH a `Gemfile` when its evidence is complete:
  every locked gem has an RBI for its locked version, a source-audited
  Tapioca-ignored version, a pure-Ruby installed source, or is a `PATH` gem inside
  the project. Tapioca RBIs drop `alias_method` inside a core reopening,
  so a gem whose RBI reopens a core-chain class is read from its
  installed source (name-keyed); with no source, only the classes that
  RBI reopens stay open. Unloaded project files are harvested the same
  way instead of blocking. `--verbose` names the gap that keeps a project
  open. A literal core `define_method`/constant mixin and a top-level
  `include M` stand down only the names they add; a core-receiver
  injection call or eval no longer stands every core class down - only
  the class it names (the blanket `core_mixin` mark for these calls,
  `eval_polluted_core` and a redundant alias chaser were removed after
  mutation showed nothing distinguished them from the name-keyed record). The stdlib inventory
  now also lists each stdlib top-level module's public surface. Fixtures
  in `crates/itaruby/tests/open_world_cli.rs`, mutants O1-O39 in
  `scripts/open-world-mutants.sh` (gate c1).

### Changed
- Instruments: `scripts/sorbet-contracts-mutants.py` runs as shards
  (`--shard K/N`, mutant `i` in shard `i % N == K-1`), each shard in its
  own persistent `mutant_lab` lab with its own five guards, and
  `--merge` is the family verdict: it accuses a shard that did not
  finish green, a shard outside 1..N, a missing guard, and a mutant run in no shard or in two
  (new `instrument-mutants.sh` case `sorbet-shard-cover`). The gauntlet
  runs the shards in parallel; CI runs them as a six-job matrix plus a
  merge job. A mutant now runs its named test alone, and the whole
  suites only when that test does not fail; the new `alone control`
  first proves every named test passes alone on the shipped source
  (case `sorbet-named-first`). Same 214 mutants, same verdicts, same
  named tests.
- Gauntlet: gates c3 (performance) and f (public corpora) run before the
  mutants, and a red one ends the run, instead of failing a closing after
  two hours (`instrument-mutants.sh` case `gauntlet-timed-first`).
- MATRIX H2 (2026-10-20): an inline `#:` RBS sig now judges only arguments
  WRITTEN as literals (E0103), like a Sorbet `sig`. It used to judge
  inferred types and accused correctly narrowed code that runs (`n &&
  f(n)`, `!!n && f(n)`, `f(n || "z")`, `case v when String`, an `is_a?`
  early return). Known false negative: a local, constant or call holding
  a mismatching value. The `compatible` arms that judged an inferred
  `Instance`/`Union` argument (`instance_compatible`, `may_be_core_value`,
  the module-instance arm) were dead after H2 and are removed, with their
  six `scripts/sorbet-contracts-mutants.py` mutants (left as `# removed`
  notes): the lower mutant count is a removed mechanism, not a lost
  control. New mutant "H2 rbs comment judges an inferred argument".
- MATRIX H6 (2026-10-20): no contract accusation (E0103/E0109) inside a
  branch a literal predicate proves dead (`x if false`, `if nil`, `unless
  true`, `false ? x : y`, the else of `if true`/`unless false`); the live
  branch is still checked. New mutant "H6 dead branch keeps its contract
  accusations".
- The w12 Tapioca closed world no longer accuses a narrowed
  `is_a?(String)` local: `String` is not final, and a subclass may define
  the name. A literal receiver still accuses.
- `sorbet/config` `--ignore` no longer hides definitions (H4, 2026-10-20).
  Ignored files are still never checked or reported (parse errors
  included), but they are read as suppression-only evidence: a constant
  defined only there (a Rails initializer's `Client = if ... end`) no
  longer reads as E0104 elsewhere, and a class they reopen is open. They
  never resolve a name to a closed class, so a test-fixture stub sharing a
  gem's name cannot cause a new E0101. `ita server` now honors the same
  `--ignore` list as `ita check` (previously it ignored `sorbet/config`
  entirely). Public corpora (no `sorbet/config`): byte-identical. Proof:
  `tests/sorbet_ignore_indexing.rs`, `scripts/ignore-indexing-mutants.sh`
  (6 mutants, gate c1).
- `--ignore` entries now match the way Sorbet does (H4b, observed on sorbet
  0.6.13437): `/`-leading entries are anchored prefixes, others match
  anywhere, whole names only. brew's `/vendor/...` entries now take effect:
  against main with B1 merged, -61 diagnostics and 0 added, all 61 inside
  `vendor/bundle` (18 E0101 + 43 E0104), now never reported. Measured
  before B1, the drift was -67: the extra 6 were `sig` E0101 on a module
  that `extend T::Helpers` (open once the vendored sorbet-runtime's
  reopening of `T::Helpers` was read), which B1 already removes. brew
  baseline regenerated, ledger in `scripts/public-baseline/README.md`.
- Disk diet for the development workflow (2026-10-04, measured on m5):
  every worktree that ran the gauntlet used to grow its own `target/`
  (~150 GiB across itaruby worktrees on 2026-09-29), and one full gauntlet
  writes ~35 GiB.
  - `./scripts/dev gates` now runs the gauntlet in ONE gate box
    (`$ITA_GATE_BOX`, default `~/.cache/itaruby/gate-box`): the calling
    tree's HEAD plus its uncommitted delta, proved equal by a temp-index
    `write-tree`, one run at a time under a lock (exit 75 while busy,
    `--wait` to queue). `--at <rev>` gates a committed revision and
    `--run <script>` runs one script there. `scripts/gate-box-selftest.sh`
    (gate c2b, CI `instruments`) proves the mirror, the lock, the
    corpora-map copy and the env cleanup two-sided.
  - Lean dev profile: `debug = "line-tables-only"`, dependencies without
    debuginfo, `incremental = false` — full test target 2.91 → 1.74 GiB,
    bytes written per mutant rebuild 0.160 → 0.105 GiB.
  - The Python mutant families share `scripts/mutant_lab.py`: a persistent
    lab per family (`target/mutant-lab/<name>/`) recopied with fresh mtimes,
    held under a lock, and aborted `INVALID-stale` unless the run rebuilt
    `itaruby_semantic` — no more full dependency rebuild per run. Proved by
    the `mutant-lab-fresh-build` case in `scripts/instrument-mutants.sh`.
  - Public corpora move to `~/.local/share/itaruby/public-corpora` (their
    old `~/Sites/temp-files` home is swept: it was archived and deleted on
    2026-09-29, turning the fail-closed public gate red on m5), fetched by
    the new `scripts/public-corpora-fetch.sh` — depth 1 at each pinned sha,
    only for repos with a baseline, the same fetcher CI now calls.
- Public baselines re-recorded for rails (−33 lines) and mastodon (−13)
  after a checked-build bisect and a line-by-line audit
  (`scripts/public-baseline/README.md`, "Regeneration 2026-10-05"). Every
  removed line is an E0104 warning that `1341582` silenced on 2026-09-22:
  its superclass reconciliation reads ambiguous ancestry as a constant
  that may exist. 45 were false positives and 1 is a version-guarded
  reference the lock never evaluates. No true positive was lost and the
  error counts are unchanged.
- Private corpus pins moved to each corpus's newest main (2026-10-07):
  corpus-a 251 -> 270 warnings, corpus-b 48 -> 53, errors unchanged. The
  same checker (4c24ff1) run on a `git archive` of each revision reproduces
  the old ceiling at the old pin and today's count at the new one, so the
  rise is content. Every warning that exists only at the new revision sits
  in a changed file and was read at its site: all are E0104 false
  positives for constants defined outside the mapped subdirectory or in an
  undeclared gem. Attribution in `scripts/corpus-baseline.txt`.

### Fixed
- A `sig` the contract grammar refuses no longer blinds its class when its
  shape is one `main` already read as type metadata (an outermost
  `returns(X)` or `void`): `sig { type_parameters(:U).params(...).void }`
  is still no contract, but it defines nothing, so the class stays closed
  as on `main` (bead ita-4xy's carve-out). On this branch any refused
  clause (`type_parameters`, ...) opened the class, and Homebrew/brew lost
  3 E0101 lines on `module Utils` (`utils/git_repository.rb:16,28,39`,
  ledger family B2) because one `type_parameters` sig in `utils.rb`
  silenced every call on `Utils` project-wide. A block of any other shape
  still opens its class. Test:
  `uncontracted_sig_of_a_recognized_shape_keeps_the_class_closed`, mutant
  "uncontracted sig shape opens its class".
- The sorbet-runtime enforcement gates can no longer be evaded (r4,
  review 5), and they read the whole project root, not only the checked
  paths: `ita check app/` now also reads `config/initializers`, `lib/`, a
  `Gemfile`, `Rakefile`, `*.rake`, `*.gemspec`, `config.ru` and `bin/*`
  under the nearest directory holding a `Gemfile`, `Gemfile.lock` or
  `.git`. Every sig in the project is inert (no E0103/E0109, no declared
  type for a consumer) when any of those files references
  `T::Configuration` or `T::Private` in any spelling (`send`/`public_send`,
  an alias constant, a `tap` block parameter, `instance_eval`,
  `T::Private::RuntimeLevels`, a bare `Configuration` inside `module T`,
  `T.const_get`, a string or symbol naming it) other than the literal
  statement `T::Configuration.default_checked_level = :always`; defines a
  method named `sig` on any receiver (a module extended after `T::Sig`, a
  reopened `T::Sig`, `define_method`/`alias`/`attr_reader`); or defines a
  `method_added`/`singleton_method_added` without `super` anywhere (a
  module extended on a subclass, a module prepended to `class << self`,
  the top level, any `define_method` spelling). A file outside the
  checked paths that defines `is_a?`/`kind_of?`/`instance_of?` makes every
  sig inert too. These were per-class checks before; any other
  `T::Configuration` setting (`enable_final_checks_on_hooks`, for one) now
  also makes every sig inert. The two E0109 lines this branch had added to
  corpus-c's baseline are retracted: that project installs a validation
  handler outside the checked app directory that reports instead of raising
  in production, so neither violation was proven to raise. The corpus is
  `new=0 gone=0` without them.
- A Sorbet `sig` no longer overrides what its method is inferred to return
  (r4, a regression against `main` 05a282e): sorbet-runtime proves a
  returned value only `is_a?`, which a decorator overriding `is_a?`, or an
  object given singleton methods, also passes. `sig { returns(User) }` over
  a body returning `UserDecorator.new(user)` no longer makes
  `.display_name` a false E0101: the declared return types a call only when
  body inference answers nothing, as on `main`. A sig's params are no
  longer bound into the method body (`u: User` typed `u` inside it), also
  as on `main`; the literal E0103/E0109 contracts are unchanged. `X.new`
  types nothing when a project singleton `new` may answer it — `def
  self.new`, `class << self; def new`, `def X.new` or `X.extend(M)` from
  outside or through a mixin hook's install, a superclass's singleton `new`, an extended or
  singleton-prepended module defining `new` or whose methods are not fully
  known, a project-side open ancestor, or an ambiguous superclass — so no
  contract is judged against a method that never runs. sorbet-runtime's
  own `T::Sig` and a descendant's `self.new` still leave `X.new` an `X`.
- A hidden definition no longer takes every contract in the project off
  where its reach can be bounded (r4). What a mixin hook installs through
  its receiver parameter (`def self.included(base)`, `def
  self.extended(base)`, and now `def included(base)` in the module's own
  `class << self`) lands only on the module's direct includers and
  extenders: each loses the contract of every name the install defines,
  or every contract when that set is unknown, and stops counting as a
  plain inheritor — so `def self.extended(base); base.prepend(M)` now
  takes `M`'s names off every class that `extend`s the module, which it
  did not before. A hook install that defines a type test is still judged
  project-wide. `k.prepend("/")`, `k.prepend(1)` and any other argument no
  module can be is `String#prepend`/`Array#prepend` (`Module#prepend`
  raises `TypeError` first), so it defines nothing. `<x>.routes.url_helpers`
  mixed into an unnamed receiver takes off only the names a Rails route
  helper can have (containing `url`, `path`, `route` or `polymorphic`,
  starting with `_`, or `initialize`); with an argument, or
  `mounted_helpers`, it stays unreadable. Every contract still comes off for a hidden definition whose
  names cannot be read on a target that cannot be bounded: a method or
  block parameter (`ObjectSpace.each_object`), a `const_get` by a computed
  name, a bare string `eval`, and a hook parameter the hook body can
  rebind (any write to it, `binding`, `local_variable_set`), which no
  longer names the includer.
- E0109 judges the whole body (review F9): it accuses only when EVERY
  return point — each reachable explicit `return` (a bare `return` is
  `nil`) and each leaf of the reachable implicit tail — is a literal and
  none fits the declared return. One non-literal point (`return nil unless
  x; x`) or one fitting literal (`return nil if RUBY_VERSION < "3.0";
  "modern"`) keeps the body silent; before, each explicit `return` and the
  tail were judged apart. A statement after one that always leaves the
  method is no return point: `return`, a receiverless `raise`/`fail`, and
  now an `unless … else …` or a `case … else` whose every branch leaves
  (a `case` without `else` falls through). A body whose every return point
  is a mismatching literal still accuses, naming them all.
- A receiver no flow walk follows is `Unknown` (review F10), so it
  dispatches to no Sorbet contract (E0103) and misses no method (E0101): a
  `for` index (`item = A.new; for item in [B.new]` no longer keeps `A`),
  every target of a nested or splatted multi-assignment (`(l, y), z = …`,
  `a, *l = …`), a pattern capture (`v => l`, `v in [l]`) or a named
  regexp capture (`/(?<l>.)/ =~ s`), and every local of a scope — blocks included, since a loop
  or closure reaches earlier reads again — holding a string `eval` (`eval`,
  or `instance_eval`/`class_eval`/`module_eval` without a block), a
  `binding` call (`binding.local_variable_set`, `binding.eval`,
  `binding.pry`), a `local_variable_set`, or a singleton method defined on
  a local (`def l.m`, `class << l`). The same shapes lose their E0101 on
  the rebound local.
- A method defined through a receiver no constant names takes its name's
  contracts off everywhere (review F5): `k.class_eval { def m }`,
  `k.class_exec`/`k.module_eval`/`k.module_exec`/`k.instance_eval` blocks,
  `k.define_method(:m)`, `k.send(:define_method, :m)`,
  `k.define_singleton_method(:m)`, `k.alias_method(:m, ...)`, `k.attr_*`,
  `def k.m`, `class << k; def m`, a refinement of an unnamed class, and
  `k.include(M)`/`k.extend(M)`/`k.prepend(M)` for every method `M` answers,
  where `k` is a local, a parameter, a block parameter (`[A, B].each`,
  `ObjectSpace.each_object`) or a call (`Object.const_get(...)`). The
  contract comes off every class and module defining that name, on both
  tracks, so it neither accuses nor types a consumer. A dynamic name, a
  string body, a block argument to a `Module`-level eval, a module whose
  methods are not fully known, a bare `eval(<string>)`, or a type test
  (`is_a?`, `kind_of?`, `instance_of?`) defined this way takes every
  contract in the project off. An `instance_eval`/`instance_exec` block
  counts only its `def`s and literal definers (other calls in it are DSL
  calls, and a block passed as `&blk` is not read: a known gap); a `send`
  of a non-literal name is a call, not a definition; and
  a mixin hook's own receiver (`def self.included(base); base.define_method`)
  is the module's includers, judged by the include-time rule below.
  Receivers written as a constant keep their per-class precision.
- `Alias = Foo; class Alias; def m` reopens `Foo`: each name the reopen
  defines takes the contract of that name off `Foo`, off every ancestor of
  `Foo`, and off the reopen, on the track it was written on.
- A project that defines `is_a?`, `kind_of?` or `instance_of?` on a core
  class or its core ancestry (its reopen, a module it includes, a definer
  aimed at it, `Object`, `Kernel`, `Comparable`, `Numeric`, `Enumerable`)
  decides what that class's literals satisfy, since sorbet-runtime tests a
  value with `is_a?`: such a literal never accuses (review F11). Only a
  readable definition counts; a body nobody can read (an unresolved gem
  module mixed into `Object`, `include T::Sig` at top level among them) is
  not taken as one.
- An RBI is never checked at runtime, so a `.rbi` declaration is never a
  contract: no E0103 or E0109 comes from an RBI anywhere, and an RBI never
  types the consumers of a method the project source defines (source
  inference governs, as before Sorbet contracts). A method that exists only
  in an external RBI (a gem ancestor, a Tapioca DSL file) keeps exactly the
  return typing its consumers had before Sorbet contracts, minus the
  declared type arguments below; its params are never judged. Measured
  against `main` at 05a282e on the same fixture: the same E0101s, except
  the one an erased element type no longer proves.
- A declared collection's type arguments never type a consumer:
  sorbet-runtime checks a generic's category, not its elements. A
  `returns(T::Array[String])` result is `Array[untyped]` to its caller, a
  `params(xs: T::Hash[Symbol, Integer])` param binds as `Hash[untyped,
  untyped]` in the body, and an RBI-only return is erased the same way.
  `T.nilable`/`T.any` keep each member's category (`T.nilable(T::Array[X])`
  is `Array[untyped] | nil`).
- A Sorbet `sig` accuses (E0103/E0109) and types its callers only where
  sorbet-runtime provably enforces it; anywhere else it is inert: no
  accusation, and no declared return or param type for any consumer. Inert project-wide when a file sets
  `T::Configuration.default_checked_level` to anything but a literal
  `:always` (`:tests` and expressions included; the literal `:never` gate
  now also stops typing), assigns any `T::Configuration.*_handler` (a
  handler may log instead of raising), or when the project's visible
  `Gemfile.lock` names `sorbet-runtime-stub` or does not name
  `sorbet-runtime` (with no lock found, sigs are judged from source as
  before). Inert per sig with `.checked(:never)` or `.checked(:tests)`.
  Inert per class when its `sig` is not provably `T::Sig`'s (no `extend
  T::Sig` or `class << self; include T::Sig` on the class or a superclass,
  no `include T::Sig` into `Object`/`Module`/`Class` or at top level, or a
  homemade `def self.sig` on that chain), or when the class or an
  ancestor defines a `method_added`/`singleton_method_added` whose body
  never calls `super`. RBI-only declarations (no source definition) are
  never accused, and keep their pre-contract return typing.
- `__LINE__` is an Integer, no longer a String, for every consumer; a
  rational (`3r`) or imaginary (`2i`) literal is Unknown to inference
  instead of a Float (no modeled type is a `Rational` or a `Complex`).
- A Sorbet contract no longer outlives a redefinition of its method. The
  `sig` is dropped, and the body kept for inference, when
  the method is redefined by an out-of-line `class << X` body, by a
  `self.extended(base)` hook install, by a named-receiver
  `class_eval`/`instance_eval`/`define_method`/`alias_method`/`send` (a
  body that cannot be read drops every contract on that class), or when
  an `include`/`prepend` may run code on the includer (an `included` or
  `prepended` hook, or a project module the index cannot read to the end,
  such as a concern with an `included do` block). A gem's own module stays
  out of reach, as for every other check. A prepend takes off the
  contract of every method its module answers, on the track it lands on:
  `prepend M` for instance methods, and `class << self; prepend M; end`,
  `X.singleton_class.prepend(M)` (a method body included) or `class << X;
  prepend M; end` for class methods. A prepended module whose method set is not fully known
  (unresolved, open, or running a mixin hook) takes off every contract on
  that track. `def X.m` written anywhere (top level, another class, a
  method body) takes off the contract of `X`'s class method `m`, and only
  that one: the instance method of the same name keeps its contract, and
  `def Integer.+` leaves the operand check alone. An `X.include(M)` or
  `X.extend(M)` written outside `X` takes off every contract on `X` when
  `M`'s chain has an `included`, `extended`, `prepended` or
  `append_features` hook, because the hook can redefine or prepend
  anything there. Any source written outside a subclass (a hooked mixin, a
  `define_method`, a `class_eval`) and any prepend of a module that is not
  fully known also keep a parent's contract off calls on a receiver of the
  parent's type. The trade-off is a false negative: a signed method loses
  its contract, including the E0109 check of its own body, whenever a
  prepend could shadow it, even if the prepended method calls `super`.
  The contract also stays off
  every call a receiver of
  that type could send elsewhere. That covers a subclass override, a
  mixin that answers first in a subclass, and, for a module's method, an
  override anywhere under an includer or extender. Each case was a
  reproduced false E0103 and has a synthetic test with a control that
  still accuses.
- Contract cost is per definition, not per call. With a `sorbet/rbi`
  directory present, every call to an unsigned method used to walk the
  receiver's whole subclass tree twice. Now the contract is resolved once
  per definition per file, the family walk runs only for a definition that
  has a contract, and the return memo is read before any contract lookup.
  Release binary on a synthetic 1500-subclass project with `sorbet/rbi`
  present: CPU user 0.83s -> 0.06s (4 calls per subclass), 13.72s -> 5.43s (40 calls per subclass; ~4.9s of it is present without sorbet/rbi too), 8.29s -> 0.32s (same, base methods signed); median of 3 runs, 2026-09-22. A counter-based test
  (`contract_work_is_per_definition_not_per_call`) bounds the work.
- The core model no longer types a consumer with a collection it did not
  prove. `+`, `concat`, `<<` and `push` answer an Array of the union of
  the receiver's and the arguments' elements, and `merge` a Hash of the
  union of both sides' pairs, when every side is a known collection;
  otherwise the elements are Unknown (`([1] + ["a"]).last`,
  `{a: 1}.merge(b: "x").values.last`). An iterator called without a block
  (`each`, `each_with_index`, `map`, `select`, `sort_by`, `find_index`,
  `Hash#each`/`#each_pair`/`#map`, `Integer#times`, `String#gsub` with only
  a pattern) is an `Enumerator`, so its result is Unknown, never the
  receiver. A method that builds its result from a block (`Hash#to_h`,
  `Hash#merge`) and `String#split`/`#chars` with a block are Unknown. A
  collection taken out of a collection (`first`, `last`, `pop`, `min`, a
  full `flatten` of nested arrays) never keeps its own type arguments,
  because it is shared by reference and `outer.first << x` changes it
  without a write. A local collection keeps its element types only when
  EVERY read of it in its scope is the receiver of a call that neither
  changes nor returns it (`first`, `size`, `map`, `select`, `+`, ...) or an
  `each` statement whose value is dropped; `arr << x`, `arr.map!`,
  `h[:k] = v`, `arr.clear.push(x)`, passing `arr` to any method, `b = arr`,
  returning it, or a string `eval`/`binding` in the scope erases its
  element types on every read there, before and after. An ivar collection
  never keeps its element types, since any method of the object (or any
  caller of a reader) can change it in place. The category is still
  typed (hover, E0101, RBS-comment E0103); a Sorbet contract judges
  literals only. The trade-off is a
  false negative: an element read of a collection that is also iterated
  for its value, passed along or held in an ivar is no longer typed, and
  `x.flatten.first` on nested arrays no longer resolves.
- Ivar proofs cost one ancestry walk per class, not one per descendant per
  read. The hidden-writer answer is memoized per class and ivar name once
  no class walk is in progress, and every ancestry it reads is linearized
  once per check; a descendant's inherited part of its ancestry is read
  only through its superclass, so the answer is unchanged. Release binary
  on a synthetic single-file chain where every class writes and reads its
  own ivar: CPU user N=400 1.80s -> 0.20s, N=800 14.13s -> 0.72s, N=3000
  826s wall -> 12.97s (the pre-regression binary measures 0.20s, 0.75s
  and 12.86s; what remains is re-parsing the file once per class walk).
  A counter-based test (`deep_hierarchy_ivar_reads_linearize_each_class_once`)
  bounds the linearizations to two per class.
- Known false negatives, documented rather than guessed. `.new` on a class
  with `extend T::Sig` does not check the arguments against `initialize`'s
  `sig`. A method with a rest (`*`), keyword-rest (`**`), block (`&`) or
  post parameter drops its whole contract, the return included, so neither
  E0103 nor E0109 fires for it.
- Bead H1: 16 sorbet-runtime `T::*` namespaces itaruby had never seen
  gave a false E0104 "unresolved constant" on correct code —
  `extend T::Helpers` (every `abstract!`/`interface!`/`sealed!`/
  `final!` class or module), every `T::Enum`, every `T::Generic`, every
  `T::Class[...]` (52x in brew per the sorbet-parity matrix's TRIAGE
  W5), and every `T::Range`/`T::Enumerator[::Lazy|::Chain]`/
  `T::ImmutableStruct`/`T::InexactStruct`/`T::Utils`/`T::Configuration`/
  `T::Types::Simple`/`T::Props::{Serializable,Constructor,CustomType}`
  reference. Found via `~/.local/share/itaruby/sorbet-parity/MATRIX.md`'s
  16 HARMFUL rows; existence and kind (class vs module) verified against
  sorbet-runtime 0.6.13036 under MRI 3.4.2 via `T.constants` reflection,
  the version MATRIX.md itself pins. Added to `declarations/gems.rbi`'s
  curated allowlist, same open/empty-namespace contract as every other
  entry: resolves the constant, never closes ancestry. A typo under any
  of the 16 (`T::Class::NoSuchThing`, `T::NotACuratedName`, …) still
  warns E0104 — this is an exact-path allowlist, never a `T::`-prefix
  suppressor. Measured on the 8 public Sorbet corpora
  (serveme/planningalerts/morph/brew/ruby-lsp/tapioca/packwerk/spoom):
  7 false E0104 removed (serveme 2, morph 2, planningalerts 3), zero new
  diagnostics anywhere; rails/mastodon/discourse public-gate output
  stayed byte-identical.
- Issue #6, FP-B: a project that reopens a gem's top-level module only to
  put its own code under it (`module Honeycomb; class NoiseCancellingSampler`)
  no longer makes every call on that module an E0101. Since the
  class-object flip such a module read as closed and empty, so
  `Honeycomb.add_field` was a "certain" NoMethodError. Measured
  2026-10-06 on six pinned public clones: 2534 such E0101 on 13 receivers
  (zammad `RSpec` 2053, gitlab-foss `Arel` 329, forem `Arel` 98, forem
  `Honeycomb` 24, gitlab-foss `Fog` 9, forem `Ahoy` 5, redmine
  `ActiveRecord` 4, gitlab-foss `Glql` 4, forem `AlgoliaSearch` 3, spree
  `Typelizer` 2, zammad `EmailAddressValidator`, spree `FriendlyId`,
  solidus `SolidusPaypalCommercePlatform`). Every silenced method was
  found defined in the gem's own source, at the version the project's lock
  names or, without a lock, at the oldest and newest its pin allows. The new
  `OpenReason::NamespaceOnlyModule` opens a module only when it is top
  level, nests at least one definition, and has no method or mixin edge
  of its own; a class, a nested namespace, a constants-only module and a
  module with its own surface keep accusing, each pinned by a
  `dark_singleton.rs` control and a mutant (CO-S..CO-V, CO-W1..CO-W5).
  All 2534 removed lines were predicted by shape and nothing new appeared;
  rails, mastodon and discourse output is byte-identical. The
  `queue_classic` fixture gained a module method of its own, because the
  new pass also opened its namespace-only `QC` and blinded CO-L.
- The CI `public` job can fail again. Its verdict step piped
  `public-gate.sh` into `tee` under GitHub's default step shell (`bash -e`,
  no pipefail), so the job reported tee's status: main's run 35762883001
  logged `RESULT: FAIL` and passed. Every workflow step now runs under
  `shell: bash` (`-eo pipefail`). `scripts/public-gate-selftest.sh` runs
  the extracted verdict block under the step's effective shell, resolved
  from the workflow, and accuses a copy with the default removed.
- Class-object flip regression fixtures now distinguish the missing `sig`
  provider from the missing instance method in the no-RBI lookup control.
  Existing return-inference fixtures declare `extend T::Sig` without
  relaxing their diagnostic or precedence assertions. Production lookup,
  `Unknown` handling, and corpus baselines are unchanged.
- Corrected Rust documentation markup for the strict clippy gate and
  retained the nested plain-definition test's singleton-track control.
- Retargeted the blind CO-R mutant to singleton lookup's effective
  open-ancestor guard. Removed the redundant emission-side blocker walk:
  open/incomplete ancestry already returns `Inconclusive`, and the RBI
  wrapper only softens verdicts. The named control now pairs the open
  receiver's diagnostic silence with the same typo on a closed receiver.

### Added
- Sorbet `sig` contracts (2026-09-22; literal-only since 2026-09-23). A
  project method's own recognized `sig { ... }` is now checked, not only
  read. The declared return types the consumer, exactly as far as
  sorbet-runtime enforces it: a collection by its category only. A contract ACCUSES only a value written as
  a LITERAL, the same rule E0108 follows: a string or symbol (plain or
  interpolated), an Integer, Float, rational or imaginary number, `nil`,
  `true`/`false`, an Array or Hash literal (whatever it holds), a range, a
  regexp, `__FILE__`, `__LINE__`, or a parenthesized literal. A body whose
  literal return contradicts the declaration is **E0109** (new code,
  Error), reported at the method name, with no call site needed: each
  explicit `return <literal>` on its own (a bare `return` is a written
  `nil`), and the implicit tail when EVERY leaf it can take through
  `if`/`unless`/ternary, `case`/`when`, a plain `begin` and parentheses is
  a literal (a missing branch is a written `nil`). Those leaves are
  accused only when NO leaf fits, because the checker cannot tell a dead
  branch from a live one: `flag ? 1 : 2.5` under `returns(String)` is
  accused, `flag ? "x" : 1` is not. A call argument written as a literal
  that contradicts a declared param is **E0103**, reported at the argument
  and naming the param. Params match the `def` by name, not by order,
  across positional, keyword and default layouts; a splat leaves positions
  unproven, and a bare keyword hash is never guessed onto a positional
  param. Everything else is never judged, however precisely it infers: a
  variable of any kind, `self`, a constant, any call (`X.new`, a call typed
  by another sig, `.to_s`), a ternary or `if` in argument position, a
  backtick command, a literal behind a `#: as` cast. Three review rounds
  found 24 false-positive shapes, almost all an inferred type held to a
  sig (dispatch to an override or an outside redefinition, an overridden
  `self.new`, a declared supertype read as exact, a setter's value,
  declared type arguments trusted as element proof, refinements); none of
  them is a literal. `void`, `abstract`, Unknown bodies, a block, loop,
  `rescue` or `ensure` in the body, code after a `return`, and an
  `if false` branch never accuse. A project that sets
  `T::Configuration.default_checked_level = :never` (a literal assignment
  anywhere in its files) runs no sig check, so no Sorbet contract accuses
  anything there. A contract written in a module named by a
  multi-argument `include A, B` (or `prepend`/`extend`), or in one of its
  ancestors, is dropped: the index linearizes that call in reverse of
  Ruby's order (a known ancestry bug, fixed separately), so which module
  answers is unproven. Declared params bind the body's locals (a
  collection by its category only). The
  contract follows the definition onto subclass receivers and onto the
  `def self.` track. Nominal types resolve in the definition's lexical
  scope. `::X` stays absolute. A dynamically shadowed prefix or a
  `type_member` resolves to Unknown and never falls back to a same-named
  global class. `T.nilable`, `T.any`, `T::Array` and `T::Hash` map when
  every member is known. An unsupported but well-formed element such as a
  shape or a `T.proc` keeps the collection's category with an Unknown
  member. A malformed expression is Unknown. A contract holds a literal to
  its collection CATEGORY only: sorbet-runtime erases type arguments, so
  `{a: 1}` under `returns(T::Hash[String, T.untyped])` runs and is not
  accused, while a Hash literal returned under `returns(String)` is. A
  `Range`, `Regexp`, `Rational` or `Complex` literal fits only a contract
  the checker cannot read (a core name it does not model, a module) and
  is accused against everything else. A MODULE-typed contract never
  accuses anything, since any class can gain a module by reflection the
  index never records as an ancestor. A class-typed contract still
  accuses a literal. Known false negatives, by design: every
  contradiction carried by an inferred value (`def f(n) = n` under
  `params(n: Integer).returns(String)`, `count` typed by another sig,
  `x = "s"; x`, `n.to_s` under `returns(Integer)`, a wrong project class
  from `.new`) is silent.
  The shared compatibility check keeps its nominal rules for the
  RBS-comment E0103, which still judges inferred values: a project class
  is held to a core scalar or collection type only when its ancestry is
  complete, no ancestor is open and no `sorbet/rbi` file declares an
  ancestor (`class SafeStr < String` IS a String), and a module-typed
  param or a module's `self` never accuses.
  A client RBI is never a contract (it is never checked at runtime): it
  neither accuses nor types a source method's consumers.
  Every shape the checker cannot prove resolves to `Ty::Unknown` and
  diagnoses nothing. That covers generics (`type_parameters`), `bind`,
  duplicate or dynamic clauses, overloads (stacked sigs), post-optional,
  rest and block parameter layouts, duplicate source definitions, open
  classes (Ruby checks such as E0108 still apply there). Inline `#:` RBS
  keeps precedence over the `sig`.
  Recognized-sig fixtures declare `extend T::Sig`. This is not Sorbet
  parity: it checks what the named suites prove and nothing more. Focused
  proof: `sorbet_contracts`, `sorbet_contract_parser` and `project_sigs`,
  plus mutants in `scripts/sorbet-contracts-mutants.py`.
- Reconcile conflicting superclass headers after project indexing instead of
  selecting the first filesystem entry. Inherited methods and constants
  become inconclusive, including navigation and global-name collisions;
  same resolved bases and ordinary reopenings retain their checks. Conflict
  uncertainty crosses intermediate qualified namespaces and blocks schema
  synthesis and Class fallbacks, without discarding a known own constructor.
  Alias traversal preserves each RHS's scope and shares class/uncertainty
  outcomes with existence checks; cycles and hop limits stay inconclusive.
  Both-order controls and isolated mutants run under local gate c1 and CI.
  Baselines unchanged; validation is deferred to the integration wave.
- Public gauntlet CI plumbing (2026-09-22): explicit measured CI timing
  column, leaving dev ceilings unchanged; only the intentionally absent
  GitLab baseline may produce an accepted incomplete result. Unbaselined
  corpora are not cloned, drift-attribution selftests join CI, and the
  replay disk stub accepts trailing-slash lab roots without accepting
  sibling prefixes. Two-sided controls accompany these decisions.
- **The class-object E0101 flip (2026-09-21).** A conclusive
  `MethodLookup::NotFound` on the class-object track is now a diagnostic:
  singleton lookup has already proved closed, complete ancestry, and its
  RBI wrapper leaves the verdict unsoftened. That verdict is the dark
  census's own `closed_notfound` bucket, so the flip is a measurement
  rather than an argument: twelve mechanisms landed first and
  the public-corpus residue fell **54 records → 8** (rails 33 → 1,
  mastodon 1 → 0, discourse 20 → 7). The 8 survivors are the 8
  diagnostics the flip emits, every one read at its byte offset and
  proven to raise (ledger in `scripts/public-baseline/README.md`):
  rails' `RaisesNoMethodError` fixture (by design), discourse's
  `raise new RuntimeError(...)` (`lib/color_math.rb:62`, a real bug —
  the validation raises `NoMethodError` instead of the intended
  message), `DiscourseAi::Agents::General.id`, three dead
  `DiffUtils.apply_hunk` calls, a dead `models_by_provider`, and a
  Zeitwerk-shadowed `DiscourseSubscriptions::User.find` masked by
  `rescue StandardError`. The bench's two open-debt rows
  (`extend_singleton_typo`, `included_hook_class_method_typo`) flip from
  miss to hit, so "Sorbet proves and itaruby does not" is now 0.
  Mutants CO-A..CO-R in `scripts/class-object-flip-mutants.sh`,
  registered in gate c1.
- Transitive `extend` ancestry (bead ita-xta): `extend M` lifts the
  instance methods of M AND of M's own `include`/`prepend` chain onto the
  class object, and an OPEN ancestor there makes the surface unreadable
  rather than empty. Closes rails' `Person::Gender.model_name` (via
  `ActiveModel::Translation`'s `include ActiveModel::Naming`) and
  discourse's `extend ActionView::Helpers::TextHelper`.
- The `Object`/`Kernel` link of the class-object chain (bead ita-obx):
  `Class < Module < Object < Kernel < BasicObject`, so a project
  reopening of `Object` — every activesupport `core_ext` — is on every
  class object's dispatch. 10 rails residue records (`A.in?(B)`,
  `X.with(...)`).
- `include Singleton` (bead ita-sgl): the mixin's `included` hook extends
  the includer's class object with `SingletonClassMethods`, so
  `instance`/`_load`/`clone` are real class methods. Doubly keyed —
  the receiver's resolved ancestry must contain `Singleton`, and the
  name must be one of the three.
- Block-nested class/module definitions (bead ita-blk): a `class`
  KEYWORD inside a class-body block takes its cref from the LEXICAL
  scope, so it is now registered at that path and born open
  (`OpenReason::BlockNestedDefinition`). The bug it fixes is receiver
  IDENTITY: `Foo.config` inside `RailtiesTest::RailtieTest` used to
  resolve to an empty `class Foo; end` stub in another sub-gem's tests.
  Side effect, measured: **30 false `E0104 unresolved constant` lines
  leave the rails baseline** — constants defined inside `test "..." do`
  blocks now resolve.
- `class << self; include M` files M on the SINGLETON surface (bead
  ita-scl) — mastodon's `DeliveryFailureTracker`.
- A bare `eval(<string>)` inside a METHOD body opens its class (bead
  ita-evb) — discourse's `AnonymousCache.__compiled_key_builder`, built
  by `eval` inside `def self.compile_key_builder`.
- `base.define_singleton_method(:x)` is read as an extended-hook install
  (bead ita-dsm), and any read of `base` the shallow hook walk did not
  consume makes the hook OPAQUE (bead ita-esc) — discourse's
  `Migrations::Enum` installs `valid?`/`values` inside
  `TracePoint.new(:end) do ... end.enable`.
- An explicit `self` receiver inside a rebindable block is as unprovable
  as a receiverless one (bead ita-slf): `self.x = v` inside
  `base.define_method(...) { }` and `Class.new(Cmd) do self.y = z end`
  name the rebound object. A NAMED receiver is untouched.
- A BARE STUB whose name the project also writes as `class X` inside a
  string literal is opened (bead ita-src) — rails'
  `app_file "...", <<-RUBY class Foo < ApplicationRecord ... RUBY`.
- `queue_classic` -> `QC` in `gem_namespace`'s override table (bead
  ita-qcn, read out of the gem archive at 4.0.0), and `BigDecimal` in
  the bundled-gem Kernel table (bead ita-bgd, invisible to
  `gen-core-inventory.rb`'s `--disable-gems` harvest for the same reason
  `gem` and `URI` are).
- Core-object reopening consult (bead ita-asx, 2026-09-21): the
  class-object track's singleton lookup now ends in the `Class`/`Module`
  INSTANCE surface — where a project reopening (`class Class ... end`,
  the exact shape activesupport's own `core_ext/class/subclasses.rb` and
  `core_ext/module/introspection.rb` ship) defines methods in project
  source. Measured on rails: **17 census residue sites resolved**
  (`ClassTest::Parent#descendants` and the `descendants` family,
  `module_parent`/`module_parent_name`/`module_parents`), 50 → 33; the
  reopening carries a real signature, so the resolution is checkable —
  `core_ext_class_reopening_arity_accuses.rb` fires an E0102 MRI really
  raises. Diagnostics byte-identical on all three public corpora (the
  consult is monotonically less diagnostic: NotFound → Found,
  invariant #1); mastodon/discourse residue untouched (no overreach).
  `lookup_singleton`'s `extends` cluster extracted into
  `extended_module_surface` (the complexity ceiling caught the inline
  version). Two-sided: the resolution fixture (MRI Clean) + the arity
  fixture (MRI Raises) + mutant MUT-U accused by the arity test.
- Census instrument fix (bead ita-census, 2026-09-21): `method_return`'s
  nested cross-file body walk no longer emits dark-census records. The
  walk's byte offsets belong to `m.file` while `dark_record` attributes
  to the file under the cursor — the same mismatch hover and
  `cast_comments` already stand down for. Measured before the fix on
  discourse: 132,455 of 319,494 rows rendered line 0 (the foreign byte
  is not a char boundary in the attributed file), live sites appeared
  as exact duplicates (own walk plus every host that pulled the body —
  mastodon's 4-record residue was 4 ghosts of ONE
  `DeliveryFailureTracker redis` site), and ghost sites appeared in
  files that never call them. After: mastodon 4 records → 1 site,
  discourse 42 records → 20 sites, **zero** closed records with
  line 0 — site-level attribution is trustworthy for the first time,
  which is what the residue audit and the eventual E0101 flip need.
  Diagnostics byte-identical (census is a side channel). Two-sided:
  `census_foreign_body_walk_records_nothing_in_the_host` (a host
  fixture with no census-able site of its own — any record is a ghost)
  and mutant MUT-T, which cuts the stand-down and is accused by it.
- Nested `def` filing (bead ita-nst, 2026-09-21): a `def` KEYWORD nested
  anywhere in a method body is now filed on the track its `self` really
  writes — `def self.x` inside a plain-yield block inside `def self.y`
  (discourse's `EmotionDashboardReport.register!` shape, 3 census residue
  sites) lands on the class-object track with its real arity, so a
  wrong-arity call on it is a conclusive E0102; a plain nested `def`
  inside an instance method files on the instance track; `def self.x`
  inside an INSTANCE method's block defines on one object's own
  singleton and the class fails CLOSED (open, never enriched). The
  prefilter grew a body-ONLY `def ` arm — over the whole def span it
  would be tautological (the span starts with `def `), which would both
  lose the prefilter's perf win and read MUT-F BLIND (measured: the
  matrix caught it). Two-sided: 4 fixtures in
  `testdata/singleton_track/` (arity accuses, instance filing, both
  fail-closed opens) each executed under MRI, plus a dark-census test
  proving the resolved shape records nothing; mutant MUT-S cuts the
  singleton filing and `nested_def_self_arity_is_checked` accuses.
  Corpora: diagnostics byte-identical (924/986/1895 on
  rails/mastodon/discourse) and the discourse census 44 → 42 — exactly the
  two `DiscourseAi::Sentiment::EmotionDashboardReport fetch_data` records
  (the census's duplicated-record bug counts that one site twice), zero new
  residue.
- Residue audit (2026-09-20): the tail-census remainder (56/4/44) audited
  family by family — full table in `scripts/public-baseline/README.md`. 2
  confirmed + 1 pending true positives, including a **real discourse bug**
  (`lib/color_math.rb:62` `raise new RuntimeError("...")` → NoMethodError
  instead of the intended message). 98 of 104 records are populated silence
  across 9 named mechanisms (block-nested class/def stubs, AS core-ext,
  extend-into-declared-external, `include Singleton`, sclass-include mixins,
  eval-built surfaces, gem-namespace receivers, `extend self`, census
  attribution noise); the class-object E0101 flip stays closed until they
  are indexed — flipping now would fire ~98 false positives. Known census
  instrument bug filed: duplicated records with wrong file/line/byte
  triples; family-level verdicts reliable, site-level locations not.
- Kernel bare-call tail inventory (bead ita-tail): `gen-core-inventory.rb`
  now harvests the PRIVATE instance surface of
  Kernel/BasicObject/Module/Class/Object into a `Class~method` section of
  `declarations/core_inventory.txt` (deliberately disjoint from the
  `Class#method` public lines, so an explicit-receiver reader can never see a
  private name; `initialize` excluded; `URI`/`pp` hand-added as
  default-stdlib extensions invisible under `--disable-gems`, same precedent
  as `gem`). The class-object track's `soften_not_found` consults it
  NotFound-only — project definitions win — and the census labels the
  silence `known_tail` so the JSONL self-describes why a site never accuses.
  Residue: 319/153/4389 → **56/4/44** on rails/mastodon/discourse, zero tail
  names left in the residue, diagnostics byte-identical everywhere.
  Two-sided: 5 fixtures/tests (raise, the family, class body, the
  project-defines-raise precedence guard, the surviving typo) and mutants
  MUT-Q/MUT-R in `scripts/singleton-mutants.sh` — cutting the consult flips
  the residue back, cutting only the label re-anonymizes the audit trail.
- Dark singleton census (`ita check --dark-singletons=<file>`): the class-object
  `Ty::Class` arms record their lookup verdict into a JSONL side channel —
  `closed_notfound` (the residue: exactly what a class-object E0101 would fire
  on) vs `open(<blocker>)` (the census reason machinery). Changes no diagnostic,
  proven byte-identical on rails/mastodon/discourse. First measured run
  (2026-09-20): residue 319/153/4389, of which 79–97% is the missing
  Kernel-private tail (`raise`, `block_given?`, `rand`, `caller`, `Array`,
  `URI`, …) called from singleton bodies — one enumerable inventory bead away
  from an auditable flip. `scripts/dark-singleton-summary` reads the JSONL.
  The census also caught a latent span bug the diagnostic path never renders:
  745 discourse residue spans (132k sites overall) land mid-character and are
  recorded flagged (`on_char_boundary: false`, `byte` offset) — filed for its
  own bead.
- Known red, not wave 2's: gate c2b's two `replay.sh` cases fail on this
  machine — `case replay-run-isolation` reports "global file has 0 lines,
  expected 2" and `case replay-build-pin` an empty witness, i.e. the replay
  benchmark judges nothing here, in BOTH the shipped script and the mutant, which
  is what the harness's own two-sided shape is designed to distinguish. The
  `gauntlet-fail-fast` and `public-gate-artifacts` cases in the same run pass, so
  the harness is alive and this is the replay's environment (it materializes
  detached worktrees of the mined corpora and runs the release binary on both
  revisions). Filed as its own finding: the replay needs a machine that holds
  those clones, and until then gate c2b stays red for a reason unrelated to the
  checker.
- Public baselines regenerated for wave 2 (commit `600bc36`): rails 6 → 1
  error, discourse 7 → 3, mastodon unchanged — **0 new lines on every repo**,
  and the seven audit rows this closes bring the public corpora to **0 false
  positives** (4 errors, all true positives already recorded). Every removed
  line is marked CLOSED in `scripts/public-baseline/README.md`, which also
  records the finding that closes bead D by measurement rather than by argument:
  `vbulletin3.rb:1339`, D's acceptance criterion, is among the lines its sibling
  suppressions removed (`git log -S vbulletin3` shows it entered the baseline
  only at `0e64c5e`), so D is dropped exactly as bead A was. The wall column is
  a load reading, not a criterion median: the first pass measured rails 3.420 s
  and discourse 24.046 s against ceilings of 3 s and 10 s on a machine at load
  8.8–22, and a same-window A/B of five alternating runs per binary gave rails
  **1.544 s (wave 2) vs 1.606 s (parent `a0492ad`) — 0.96x, no regression**. The
  public gate's time verdict is therefore flaky under fleet load and must be
  re-measured with the parent before it is believed; its ceilings are unchanged.
- Two harness defects found and fixed by measurement, both the same family — a
  red for the wrong reason. `scripts/operand-types-mutants.sh` M14 and M15 went
  INVALIDO (`anchor matched 0 times`) because wave 2 put `note_load_hook_base`
  between the recursion and its neighbour, and added `def_locals` to the def
  frame; both anchors were re-derived and re-counted with the harness's own
  `src.count(needle) == 1`, and a sweep over all 111 anchors across the nine
  harnesses now reports zero broken. `scripts/inference-bench-selftest.sh`
  aborted before its first case under `set -u` — `${extra[@]}` on an EMPTY array
  is an unbound-variable error in bash < 4.4, which is macOS's `/bin/bash` — so
  the bench had no guard at all while gate g reported FAIL for a reason that had
  nothing to do with the bench; the `+` form fixes it and all thirteen mutants
  now accuse.
- Gate 0b — the MRI interpreter precondition (learned 2026-09-19, binding,
  measured): a local gate run whose PATH put `/usr/bin` ahead of mise's shims
  ran gate a on ruby 2.6 and failed INSIDE an operand-type fixture
  (`refined_integer_plus_silent.rb … syntax error, unexpected '='`) — ~70
  minutes of gate c1 spent before the two mutant families that run that suite
  aborted on `baseline is not green`: a red for the wrong reason, and the guard
  that caught it was the harness's own baseline check, working correctly. The
  gauntlet now states the interpreter before anything runs it — `PASS ruby
  3.x`, or a FAIL naming version and path — so that verdict costs two seconds.
  Proved both sides: with `/usr/bin/ruby` 2.6 first it accuses, with mise's
  3.4.2 first it stays silent. A MISSING ruby is still not a failure: the MRI
  legs skip by design.
- Attributed-mixin family (bead ita-a8z, phase A): three suppression-only
  mechanisms that close rails' 160-site `Rails::AppBuilder` E0101 cluster with
  ZERO new diagnostics — rails 166 → 6 errors (`new=0`, `gone=160`), mastodon
  and discourse byte-identical, measured on the pinned trees (2026-09-19).
  Mechanism 1 opens the class a mixin call's RECEIVER names (`X.include(M)`
  with a literal constant, or the value of a resolvable expression) when `M`
  defines `method_missing`/`respond_to_missing?`; mechanism 2 reads a local
  assigned from a project method whose body is a ternary of constant paths
  (`builder_class = get_builder_class`); mechanism 3 files the names a literal
  list crossed with an interpolated `class_eval` string defines
  (`%w(a b).each { |m| class_eval <<-RUBY def #{m} ... }`). Keyed on the
  RECEIVER, never on "some module answers every name" — the receiver-blind
  form silenced 222/222 of rails' baseline E0101 (AGENTS.md). INSTANCE track
  only: `X.extend(M)` is deliberately not attributed, because the index's
  `open` flag is read by both lookups and the arm's only effect was silencing
  INSTANCE lookups `extend` never justifies (the three public corpora are
  byte-equal with it gone). Mechanism 3's marginal on those corpora is zero in
  the configuration that ships — it is kept for the shape its own fixture
  proves against MRI (a method-PARAMETER include receiver, where no
  receiver-keyed mechanism can attribute anything), and its earlier "95 sites"
  credit was it measured WITHOUT mechanism 2. The harvest files names only
  where the eval body really runs: `Other.class_eval` inside `class Bar` no
  longer invents a method on Bar. Two-sided proof in
  `scripts/mixin-attribution-mutants.sh` (gate c1): nine mutants, one decision
  each, every one accused by a NAMED test, source restored byte-identical with
  `cmp`, `INVALIDO` when an anchor stops matching. Ten fixtures in
  `testdata/mixin_attribution/`, every accusing one MRI-raised and every silent
  one MRI-clean (the cross-file pair loaded together), plus a two-file test for
  the cross-file resolution the phase-2 map exists for.
- Fase A/onda 2 (beads B, H, C, E, F): five more fail-closed suppressions, each
  closing a measured false positive on the public corpora, each proved
  two-sided. `run_load_hooks(<literal symbol>, <literal base>)` opens the base's
  INSTANCE surface as `EvalOrSend` — nobody showed this checker a `class_eval`
  into it — taking rails' `activesupport/test/lazy_load_hooks_test.rb` from
  three E0101 to zero (rails-head 6 → 3 errors, discourse byte-identical,
  mastodon unchanged; `scripts/lazy-load-mutants.sh`, 6 mutants). A
  `self.extended(base)` hook files what it installs on the extender's real
  surface — `base.delegate` with positional literal symbols, `base.define_method`
  with a literal, a literal `base.class_eval do ... end` body, `def base.x` on
  the SINGLETON surface where it lands — and opens the extender when the install
  is provably there but its name set is unreadable (send/instance_eval/string
  `class_eval`/dynamic `define_method` or `delegate`/`prefix:`); rails-head 3 → 2
  (`activemodel/test/cases/naming_test.rb:333`), the `route_set_test.rb:18` true
  positive stays (`scripts/extended-hook-mutants.sh`, 19 mutants). `respond_to?(:m)`
  / `(:m, true)` and `x.is_a?(Class|Module) && x < Base` suppress the call they
  prove, in the branch where the predicate held and in the right operand only,
  keyed on the resolved PATH rather than resolvability — rails legitimately
  reopens the core `Class`, and a resolvability bail made the guard fire on the
  file alone while missing in the merged project
  (`scripts/guard-narrowing-mutants.sh`, 10 mutants). A call that is the direct
  subject of `assert_raises`/`assert_raise` or of `expect { }.to raise_error`
  enters the existing suppressed mode, span-keyed so a nested call keeps firing
  (`scripts/asserted-raise-mutants.sh`, 6 mutants), and the rebindable-block
  guard moved above the `lookup_method` dispatch so the Found/arity path
  consults it too, its NotFound-arm copy deleted
  (`scripts/rebindable-guard-mutants.sh`, 3 mutants). All five families wired
  into gate c1. Bead A was DROPPED on re-measurement, not implemented: its two
  discourse lines do not exist on the pinned corpus
  (`migrations/tooling/scripts/benchmarks/` is absent at `eff62154`; the ledger
  already records both as GONE), and the receiverless-versus-explicit-receiver
  distinction it needs lives in `check.rs`, not in the index — its corpus
  acceptance is empty and any index-only softening would break the control that
  must keep accusing. The narrower fail-closed arm was kept over the brief's
  wider one after measuring both: identical corpus counts, and the wider form
  fabricates uncertainty from calls that install nothing.
- `scripts/gate-triage`: routes a finished gauntlet run to its next action,
  reading `target/gauntlet/digest.json` only. Deterministic rules over digest
  features carry the routing — perf red without a parent-revision measurement
  (re-measure before believing), corpus revision drift (content vs detection
  drift), corpus error drift (audit new diagnostics as true positives or
  revert), artifact absence (absence is never agreement), public drift
  (unaudited until the ledger has a verdict), loaded host (load1 > 8 marks
  every ceiling suspect) — and four optional Jev judgments
  (`typesafe/jev-1.13`, ~0.6 s and ~US$0.00005 per call, measured
  2026-09-18) refine the route without ever creating, dismissing or blocking
  one. The instrument is advisory only: it never gates, exits 4 fail-open on
  transport trouble, and the state it sends to the model is a proven pure
  function of the digest (the secrecy wall travels with the digest). Two-
  sided proof in `scripts/gate-triage-selftest.sh`, wired as gate c2c:
  eight fixture runs routed exactly (green routes nothing), ten cmp-guarded
  mutants each accused by its named guard, unknown answer keys rejected with
  exit 2, a byte ceiling on the green state (1723 B measured).
- `scripts/gate-digest`: the gate suite's verdict as ONE compact JSON
  (`target/gauntlet/digest.json`, 1791 B all-green) instead of the ~115 MB
  `target/gauntlet/` holds — per-gate status, one-line reason and numbers
  (test counts, warning ceiling `x <= y`, bench ms vs ceiling, mutants
  accused/total, corpus new/gone counts and an error-set hash), the machine
  load at gate start, and for a FAIL the exact artifact path plus the line
  numbers to open. `gauntlet-gates.sh` now records its transcript to
  `target/gauntlet/transcript.txt` and calls the digest on every exit path,
  including the two early build failures; the digest is a reporter and can
  never change the gate's exit code. Private corpus artifacts yield counts,
  hashes and line numbers only — never content (secrecy wall); a PASS whose
  evidence file is missing or empty is reported `FAIL "artifact absent"`,
  never PASS. Two-sided proof in `scripts/gate-digest-selftest.sh`, wired as
  gate c2b: four fixture gauntlet directories under
  `scripts/gate-digest-fixture/` plus five cmp-guarded mutants, each accused
  by its own named case with the green case proved still green.
- E0108 asks whether the OPERATOR was polluted, not whether the class was
  touched. The blanket question ("did anything reach this core class?")
  is what the closed-world lookup needs and not what an operator check
  needs, and the difference is measurable: across rails, mastodon and
  discourse, 248 methods are defined directly inside core-class
  reopenings and ZERO of them is an operator or a coercion hook. So every
  pollution source is now collected WITH the names it can define
  (`index.rs`'s `PollutionSource`: a reopening's merged fragment, a
  `refine` block, an `include`d module's method set, a literal
  `define_method`/`alias_method`/`attr_*`/`delegate` injection — all
  readable; a string eval, a class-body block, a dynamic name, an
  unresolvable module — all `Opaque`, standing that ONE class down; a
  bare `eval(<string>)` — still every class, for every name), and
  `check.rs`'s `core_ops_unpolluted` asks the two questions MRI actually
  answers.
  The two sides are asymmetric because ruby 3.4.2 is, and both
  transcripts are in `core.rs`: on the RECEIVER only its own class
  counts, since `class Object; def +(o); end` leaves `p 1 + "s"` raising
  while `class Integer; def +` and `Integer.prepend(P)` make it print;
  on the ARGUMENT the whole ancestry counts, since `Object#coerce`,
  `Kernel#coerce` and `String#coerce` each make `1 + "s"` print `2`
  — and the hook is per pairing, `to_str` for a String receiver
  (`Object#to_str` makes `"R$" + 2` print `"R$o"`), `coerce` for a
  numeric one, with `to_int` measured NOT on that path at all.
  `method_missing`+`respond_to_missing?` on the argument's class count
  too (they make `"a" + 1` print `"amm"`); on the receiver's they do not,
  and `class Integer; def method_missing` is now a true positive.
  What it buys, measured with a `p 1 + "s"` probe added to a copy of each
  public corpus: mastodon goes from silent to ACCUSING — its only core
  reopening is `Numeric#to_json_c14n`, which cannot change `+` — while
  rails and discourse stay silent, each for one measured reason that is
  now the only thing left in the way: a bare `eval(<runtime string>)`
  (62 sites in rails, 120 in discourse). Whether an unreadable runtime
  string should stand E0108 down at all, given the checker already
  tolerates the identical unmodeled risk from every undeclared gem in
  the Gemfile, is the one switch this change deliberately leaves to the
  owner. Two limits are deliberate and pinned by their own tests:
  `Integer.include M` where `M` defines `+` stays silent though MRI
  raises (`include` inserts below the class, so `Integer#+` still wins),
  and a block evaled into a receiver nobody can name records nothing
  (`obj.instance_exec(&blk)` is ordinary Ruby — treating it as
  fail-closed stood every core class down on mastodon).
  The blanket fields E0108 no longer reads are still the closed-world
  lookup's, so they got the controls they had been borrowing from the
  E0108 suite: eight new tests in
  `crates/itaruby_semantic/tests/core_conclusive.rs` prove a refinement,
  an aliased refinement, an unnamable refinement, a string eval, an
  aliased eval and a bare eval each stand the conclusive lookup down,
  with a per-class control and an unpolluted control. The mutation matrix
  grew to 42 (M29–M47) and two of its own defects were found by it: a
  body reader whose every verdict the merged fragment already gave was
  DELETED rather than kept as dead defence, and `run_suite` was missing
  `--no-fail-fast`, so a control in the second suite could be reported
  as passing while it had never run.


- Eleven curated public gem namespaces in
  `crates/itaruby_semantic/declarations/gems.rbi` (wave 14): karafka
  2.6.1 (`Karafka`, `Karafka::Admin`), money 7.1.1 (`Money::Currency`),
  flipper 1.4.2 (`Flipper::Actor` and the
  `Flipper::Adapters::ActiveRecord::Gate` owner chain), rails
  activestorage (`ActiveStorage::FileNotFoundError`) and activeresource
  6.2.0 (`ActiveResource::ConnectionError`,
  `ActiveResource::UnauthorizedAccess`). Every name was read in the gem's
  own public source before curation — the file and version of each are
  recorded in `gems.rbi`'s wave-14 comment — never inferred from a corpus,
  which only ever says a name is unresolved, not that it exists.
  Measured both directions: corpus-a 290 -> 251 E0104 (-39: 23 money, 6
  karafka, 6 activeresource, 3 flipper, 1 activestorage) with its single
  error hash byte-identical, corpus-b 52 -> 51, corpus-c unchanged (179
  warnings, its four error hashes exactly the baseline set), and
  rails/mastodon/discourse unchanged in BOTH directions — zero warnings
  silenced and zero added on the public corpora, so no declaration
  reaches past the gem it names. corpus-a's ceiling tightens 284 -> 251
  in the same commit (slack is debt); corpus-b's 51 is still above 48 and
  its ceiling is deliberately untouched.
  Two-sided proof in `crates/itaruby_semantic/tests/declarations.rs`:
  `wave14_nested.rb` exercises every new namespace in a plain reference
  AND in a `rescue` clause (three of the measured sites are rescues,
  where an unresolved name is a rescue that can never match), and
  `wave14_nested_control.rb` keeps four undeclared siblings — one under
  each curated namespace — warning E0104, so the entries stay exact
  paths and never become the prefix fallback this repo reverted.
  Deliberately out, documented as ceilings rather than fixed:
  `HTTParty::COMMON_NETWORK_ERRORS` (a VALUE constant; this file carries
  only namespaces) and five first-party private-gem sites, which ship in
  no public gem and so can never enter a public declaration file.
- Singleton track, class-level attribute macros (probe at de28b40 →
  588b5ed): the receiver spelling `singleton_class.attr_accessor :a`
  files on the class-object track — the largest rails residue family
  (ActiveSupport::Dependencies, ActionDispatch::ExceptionWrapper,
  ActiveModel::Translation, ~90 of the 121 explicit-receiver sites);
  `class_attribute` files reader/writer/`a?` (predicate unless a
  literal `instance_predicate: false`, instance sides behind the
  documented option chain, dynamic options read as "defines
  everything"); `thread_mattr_*`/`thread_cattr_*` join the mattr arm.
  Rails explicit-receiver residue 121 → 42.
- Singleton track, mocking gems: `X.any_instance` softens to
  `Inconclusive` while rspec-mocks or mocha is in the project's own
  `Gemfile.lock` (name-keyed in `soften_not_found`, never blanket; no
  curated declaration exists for either gem and declaring
  `Module#any_instance` would have softened every singleton lookup
  project-wide). Discourse explicit-receiver residue 160 → 14; rails,
  mastodon and the private corpus have neither gem in their locks and
  are untouched by construction.
- `scripts/singleton-mutants.sh`, running as gate c1: seven mutants,
  each removing exactly one load-bearing decision of the singleton
  track (receiver-spelling filing, class_attribute predicate, thread
  variants, the any_instance softening, the `_exec` prefilter family,
  the concern-edge gate on the `class_methods do` harvest) plus the
  `gem_namespace_key` camelize key, each accused by a NAMED test.
- The `class_methods do` harvest is gated on the concern edge: a
  non-concern module's block can no longer invent a closed
  `M::ClassMethods` surface (measured: 123 of 125 corpus sites carry
  `extend ActiveSupport::Concern` before the block in the same file).
- BODY_DEF_NAMES covers the `_exec` rebind family
  (`instance_exec`/`class_exec`/`module_exec`), and
  `dynamic_def_prefilter_covers_every_reacting_name` pins prefilter and
  `body_def_reason` name by name — the pin the doc comment had been
  naming without shipping.

- E0108, operator operand type mismatch: `price = 100; label = "R$
  #{price}"; price + label` is now an error, where the checker used to be
  silent (measured silent on build sha 7f289c1b). MRI raises
  `TypeError: String can't be coerced into Integer` on that line, and the
  diagnostic points at the operand, naming both types: ``error[E0108]:
  `+` on Integer expects a numeric operand, got String``. Covers
  `Integer`/`Float` `+ - * /` against a `String`/`nil` operand and
  `String#+` against an `Integer`/`nil` one.
  The proof required is deliberately doubled, because flow-sensitivity
  alone cannot see a reassignment BELOW the operator: the walker's env
  must already know the type AND every write to that local inside the
  same Ruby scope (`prove_operand_locals`) must be a literal of the same
  type. One disagreeing write, one `+=`/multi-assign/`for`/`rescue =>`
  binding, one shadowing block parameter, one parameter of the enclosing
  `def`, or one `eval` anywhere in the scope, and the site goes silent.
  `def`/`class`/`module`/`class << self` each get their own map, the way
  Ruby scopes locals.
  Nothing coercion-shaped is modeled: if the project or any declaration
  reopens either operand's core class, or REFINES it
  (`refine Integer do def +(o) ... end end`, see Fixed below), the site
  stays silent, through the same `core_class_unpolluted` signal E0101
  already uses — BOTH sides, since `coerce` lives on the argument's
  class. Both shapes really run clean under MRI (`class String; def
  coerce` prints `200`; `class Integer; def +` prints `joined:R$`),
  which is why accusing them would be a false positive on a working
  program.
  Fixtures in `testdata/operand_types/` (five accusing, four silent),
  each ending in a top-level driver so `ruby` really executes the body
  the checker read, with `mri_ground_truth_is_executed` asserting the
  outcome per fixture — `TypeError` on the same line E0108 blames, a
  clean exit, or a counted number of rescued `TypeError`s where itaruby
  is deliberately silent (the binding-form and parameter rules'
  accepted false negatives). Plus
  `crates/itaruby_semantic/tests/operand_types.rs` and
  `scripts/operand-types-mutants.sh`, the mutation matrix as a runnable
  script rather than a narrated one: twenty-four mutants (M1a/M1b,
  M2–M7, M13–M28), one decision removed at a time, each demanding a
  NAMED test fail — each half of the proof, each pollution gate, the
  `+`-only restriction, the severity, the parameter poisoning and every
  refinement and eval-body decision. It restores both sources
  byte-identical with
  `cmp` and prints `INVALIDO` instead of passing when an anchor stops
  matching. Wired as gate c1 of `scripts/gauntlet-gates.sh` together
  with `scripts/const-missing-mutants.sh`, which had shipped unwired —
  a probe nothing executes decays into narration.

- Singleton-track index knowledge, step 1 of the program pinned in
  `crates/itaruby_semantic/tests/singleton_lookup.rs`:
  `attr_reader`/`attr_writer`/`attr_accessor` inside `class << self` are
  now filed on the CLASS-OBJECT track instead of the instance track,
  where no singleton lookup ever looked. MRI agrees on both halves —
  `Config.endpoint` works and `Config.new.endpoint` raises
  `NoMethodError` — so the move is a correction, not a widening. What it
  makes observable is the arity that rides on a `Found` lookup:
  `Config.endpoint("x")` on an `attr_accessor` reader is now
  `error[E0102]`, and MRI raises `ArgumentError: wrong number of
  arguments (given 1, expected 0)` on that same line. Openness is
  untouched, so the residue this unlocks is knowledge banked for the
  singleton `NotFound` report, not a new diagnostic family.
  Step 0 of the same program measured that residue first, with an
  instrumented build, per corpus and bucketed by why the method really
  exists at runtime (histogram in `singleton_track.rs`'s header):
  rails 888 sites (703 with an explicit receiver), mastodon 58 (36),
  discourse 4803 (4109), corpus-c 1701 (2). `class << self` `attr_*`
  itself contributes ZERO of them today, which is why this step ships as
  banked knowledge plus its arity test rather than as a corpus delta.
  Fixtures in `testdata/singleton_track/`, all MRI-executable, plus
  `crates/itaruby_semantic/tests/singleton_track.rs`.

- Singleton-track step 2, family (b): `extend self` and
  `module_function` now put a module's instance methods on the module
  OBJECT, modeled as the `extend <own path>` edge `lookup_singleton`
  already walks. `extend self` used to open the module instead
  (`OpenReason::DynamicMixinArg`) — it is the one `extend` argument
  whose target is never in doubt. `module_function` was treated as a
  plain visibility modifier, which is why `ActionCable.server`
  (`module_function def server`, 49 measured sites) and
  `Mastodon::Version.user_agent` (bare modifier) were invisible.
  Residue re-measured on the same four corpora: this family went from
  68/14/196/0 sites to 0/0/0/0, and the totals from
  888/58/4803/1701 to 650/44/4576/1701 (explicit-receiver
  703/36/4109/2 to 478/22/3898/2). Every public error set and the
  private corpus-c set stayed byte-identical, as required of an
  index-only step.

- Singleton-track step 3, family (c): a module that
  `extend ActiveSupport::Concern` and defines a nested `ClassMethods`
  module now carries an `extends` edge to it, so those methods answer on
  every includer's class object — the idiom behind
  `AdminDashboardIndexData.fetch_cached_stats`
  (`StatsCacheable::ClassMethods`) and behind the concern half of the gap
  characterized in `singleton_lookup.rs`. It keys on the literal
  `ActiveSupport::Concern` edge and requires the nested path to exist in
  the index: no `ClassMethods`, no edge, never a guess. Residue for this
  family went 0/0/4/0 to 0/0/0/0; totals 650/44/4572/1701 (explicit
  478/22/3894/2). Public and corpus-c error sets byte-identical.

- Singleton-track step 3b: the `class_methods do ... end` spelling of a
  concern's class methods. ActiveSupport::Concern `const_set`s a real
  `ClassMethods` module from that block, so the block's `def`s are now
  harvested onto a synthetic `<concern>::ClassMethods` fragment carrying
  the same `extends` edge step 3 added for the written-out module — one
  mechanism, both spellings. Openness is preserved (the block still opens
  the concern), so this banks knowledge rather than closing anything.
  It does fix two false positives on rails: `E0104 unresolved constant
  ConcernTest::Baz::ClassMethods` at
  `activesupport/test/concern_test.rb:81,87` is gone, because the
  constant really exists at runtime — rails' own passing tests in that
  file assert it is the module extended onto the includer. The rails
  baseline is regenerated (1092 -> 1090 lines, 167 errors unchanged, 925
  -> 923 warnings) with the audit recorded in
  `scripts/public-baseline/README.md`; mastodon and discourse are
  byte-identical.

- Fixed: a `Gemfile.lock` gem whose namespace carries a capital the
  segment boundaries do not predict was invisible to
  `apply_gem_reopenings`, which compared the camelize GUESS by exact
  string equality (`rspec` -> `Rspec`, never `RSpec`). Both sides now
  reduce to `discovery::gem_namespace_key` — ASCII-lowercase, separators
  dropped — so `connection_pool`/`ConnectionPool`,
  `message_bus`/`MessageBus` and `activesupport`/`ActiveSupport` pair up.
  Measured by reopening site on the reference corpora before the fix:
  mastodon `ConnectionPool` (2 sites), discourse `MessageBus` (1).
  The `wikicloth`/`fastimage` override entries are deleted: the key
  absorbs them. What remains in the table is only the kind the key
  cannot derive — a namespace differing in LETTERS — and each entry is
  read in the gem's own source at the locked version:
  `kt-paperclip` 8.0.0 `lib/paperclip.rb:82` (`module Paperclip`) and
  `ruby-vips` 2.3.0 `lib/vips/image.rb:9` (`module Vips`).
  SEGMENT matching, the tempting generalization, is refused and pinned by
  a control test: measured on the same corpora it would have blinded
  `Api` (145 reopening sites in mastodon, via `elasticsearch-api`),
  `Auth` (16 in discourse, via `auth-sanitizer`), plus `Scheduler`,
  `Form`, `Event` and `Web` — all of them the project's own namespaces.
  All four corpora unchanged in the diagnostic direction: errors
  byte-identical, warnings 923/986/1890 and corpus-c 179 unmoved.
  CORRECTION (measured 2026-09-17, after the commit above): the same
  entry first claimed the singleton `NotFound` residue was "identical at
  650/44/4572/1701". That number came from a probe build made BEFORE the
  fix was committed — `git checkout feat/singleton-track -- crates/` in
  the probe worktree while the fix was still uncommitted, so the probe
  measured the unfixed comparison and the reported "identical" was the
  same number twice. Re-measured on a probe built from the fixed source,
  the residue DROPS: rails 650 -> 299, mastodon 44 -> 22, discourse
  4572 -> 1534, corpus-c 1701 -> 1701 (explicit receivers
  478/22/3894/2 -> 130/0/861/2). Discourse's 2861 `RSpec.*` sites are
  now zero, which is exactly what the fix predicted: `rspec` is among the
  305 namespaces discovery parses from that lock, and
  `apply_gem_reopenings` opens 2862 classes with `RSpec` in the set.
  corpus-c does not move for a narrower reason, also instrumented: its
  `Gemfile.lock` exists (one directory above the checked root, found by
  the upward walk) and maps 291 namespaces opening 3117 classes, but it
  declares no `rspec`-prefixed gem, so `RSpec` stays closed there — and
  its residue contains zero `RSpec` receivers anyway: 92 distinct
  receivers, 2 explicit-receiver sites out of 1701, essentially all
  receiverless self-sends inside open-shaped classes.

- Fixed: `scripts/public-gate.sh` reported "public errors match baseline
  exactly" for all three repos, in ~0.01s each, while measuring nothing.
  It never created `$ART`, so on a tree without `target/gauntlet` every
  redirection failed and `comm` compared two files that do not exist —
  agreement by absence. Reproduced against the committed script
  (0.013s/0.009s/0.009s, exit 0). It now `mkdir -p`s the artifact
  directory, deletes the per-repo artifacts it is about to write, and
  asserts each one exists and is non-empty before comparing; a missing or
  empty artifact is a FAIL that names the path, never a PASS. Wired as a
  fourth case in `scripts/instrument-mutants.sh` (gate c2b): the mutant
  with the guard removed reports agreement with no artifact on disk, the
  shipped script both measures for real and fails loudly on an unwritable
  artifact directory.
- `scripts/gauntlet-gates.sh` now exports
  `CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$ROOT/target}`. Two worktrees on
  this machine share one `build.target-dir`, and the gate's own
  `$ROOT/target/release/ita` already assumed otherwise: the build went to
  the shared directory while every binary-consuming gate read a path that
  build never wrote.

- Singleton-track step N+1, shape (1): the singleton reached by NAME
  rather than by lexical position. `X.singleton_class.include/prepend M`
  now puts M on X's class-object track (the `extends` edge
  `lookup_singleton` already walks), `.singleton_class.extend M` opens X
  instead of guessing, and `class << X` with a constant expression walks
  its body as X's singleton so `def`/`attr_*` land there and anything
  else opens X. `FileScan` had seen the `prepend` call all along and
  filed it as an INSTANCE-track dynamic mixin — true of a plain
  `prepend`, wrong through `singleton_class` — which is why discourse's
  205 `DiscourseEvent.track_events` sites sat in the residue.
  A patch applies ONLY to a path the project really declares
  (`apply_singleton_patches`, a resolve-last pass reading `by_path.get`,
  never `intern`). The first version interned, and discourse's
  `TCPSocket.singleton_class.prepend` invented a closed, method-less
  `TCPSocket`: one new E0101 on `TCPSocket.new(...).close` at
  `spec/support/nginx_test_proxy.rb:145`, code that runs. That trap is
  now a test of its own.
  Residue (probe rebuilt from this exact source): rails 299 (130
  explicit) unchanged, mastodon 22 (0) unchanged, discourse
  1534 -> 1312 (861 -> 639 explicit), corpus-c 1701 (2) unchanged.
  `DiscourseEvent` drops from 224 sites to 2, both of them
  `DiscourseEvent.raise` — a `raise` inside `def self.trigger`'s rescue,
  i.e. Kernel, not a class method.

- Singleton-track step N+1, shapes (2)-(4): a class whose singleton
  surface cannot be proven closed now says so.
  Shape (2) is the one that mattered and the one that was a latent
  invariant #1 bug: `def` bodies are never walked, so a class that
  installs its class methods with `define_singleton_method(key)` inside
  `def self.*` looked CLOSED with none of those names in it — discourse's
  `GlobalSetting` (`app/models/global_setting.rb:5`, `:69`, `:262`), 275
  residue sites, silent today only because the `Ty::Class` `NotFound`
  arm is characterized silent. Bodies are now scanned for definition
  shapes (`define_method`/`define_singleton_method` with a non-literal
  name, `alias_method`, `attr_*` with a non-symbol, `class_eval`/
  `module_eval`/`instance_eval`), attributed BY RECEIVER: implicit/`self`
  (or `singleton_class`) opens the enclosing class, a literal constant
  opens that constant by name, a dynamic receiver opens nothing.
  Attribution is not cosmetic — attributing a nested implicit-receiver
  call inside `MountedHelpers.class_eval do ... end` to the enclosing
  class opened `ActionDispatch::Routing::RouteSet` and swallowed a
  baseline rails E0101.
  Shapes (3) `extend <non-constant>` and (4) singleton
  `method_missing`/`respond_to_missing?` were already handled; they now
  have MRI-executed fixtures and tests so a later narrowing cannot
  silently close those classes.
  Perf: walking every body unconditionally measured `check/project_index`
  at 10.71 ms against a 7.04 ms ceiling, so a substring prefilter over
  the def's own span runs first (the technique the `NotImplementedError`
  scan already used). 6.20 ms after, against 6.13 ms for the parent
  revision measured in the same window — the ceiling is NOT tightened:
  this change spends slack, it does not create it. The prefilter's first
  version omitted `instance_eval` and the probe caught it as 10 MISSING
  discourse findings; the list is now pinned by a behavioral test over
  one fixture class per shape.
  Residue (probe rebuilt from this exact source): rails 299 -> 279 (130
  -> 121 explicit), mastodon 22 (0) unchanged, discourse 1312 -> 1023
  (639 -> 430 explicit), corpus-c 1701 (2) unchanged.

- Singleton-track family (e): the stdlib's own class-object surface,
  generated. `declarations/stdlib_singletons.txt` carries 7180 unique
  `Namespace.method` pairs harvested from the Ruby runtime by
  `scripts/gen-stdlib-singleton-inventory.rb` — one `--disable-gems`
  subprocess per stdlib lib, exactly the shape
  `gen-stdlib-inventory.rb`/`gen-core-inventory.rb` already use, plus a
  base-process pass for the namespaces that exist before any `require`
  (`Kernel`, `Math`, `Process`, ...). Hash-locked by
  `L2.GENERATED_FILES_ARE_LOCKED`.
  The harvest is `singleton_methods(true)` minus everything
  `Module`/`Class` answer, not `singleton_methods(false)`: the first
  version missed `SecureRandom.uuid` outright, because SecureRandom gets
  its surface by extending `Random::Formatter` and defines nothing
  directly. Consumed by `soften_not_found` on the singleton track only,
  suppression only, and deliberately ungated on `require` — gating is
  the only direction that could turn silence into a diagnostic on code
  that runs.
  The two exclusions the generator applies (the `Module`/`Class`
  surface `core.rs` already models, and the ten core classes
  `core_inventory.txt` owns) are asserted against the COMMITTED file by
  `crates/itaruby_semantic/tests/stdlib_singletons.rs`, so a
  regeneration that widens the inventory fails the build instead of
  quietly doubling it. The consumer is pinned two-sided in the same
  file: `FileUtils.mkdir_p`/`SecureRandom.uuid`/`Kernel.rand` known,
  `FileUtils.mkdir_pp`/`SecureRandom.uuidd`/`Workspace.prepare` not.
  Residue: rails 279 (121 explicit) unchanged, mastodon 22 (0)
  unchanged, discourse 1023 -> 753 (430 -> 160 explicit), corpus-c 1701
  (2) unchanged. Perf `check/project_index` 5.86 ms against the 7.04 ms
  ceiling.

- An executable inference benchmark against Sorbet,
  `scripts/inference-bench.rb` (gate `scripts/inference-gate.sh`, guarded
  by `scripts/inference-bench-selftest.sh`, documented in
  `scripts/inference-bench-README.md`). Twelve self-contained cases, one
  directory each, on which MRI is the ground truth: every `accuse` case
  must really raise and every `silent` case must really run clean, so no
  row is a human's opinion. Scoreboard on 2026-09-17: 4 cases both
  checkers prove, 2 Sorbet proves and itaruby does not
  (`extend_singleton_typo`, `included_hook_class_method_typo` — recorded
  as our gaps, not omitted), 2 both correctly silent, and 3 silence rows
  that carry a positive control, a sibling fixture with the same dynamic
  shape plus a typo that MRI really raises, so a checker blind to the
  whole surface cannot score as "correctly silent".
  The claim is scoped, and the scope is printed with every run: zero
  gems, zero Tapioca/generated RBIs, zero itaruby curated declarations,
  every fixture pinned `# typed: true`, `srb 0.6.13437`. Neither tool
  gets its declaration pipeline, so nothing here measures either tool on
  a real application. **No timing, speed or throughput claim is made or
  measured.** On the 3 rows licensed to say "Sorbet cannot prove this
  without an annotation", the bench re-runs Sorbet on the SAME program
  (byte-identical, sha-checked) plus the sig or RBI a human or Tapioca
  would write, and measures it clean; rows with no such leg are reported,
  never claimed. This is not a parity benchmark.

- ActiveSupport's `mattr_accessor` family (`mattr_reader`,
  `mattr_writer`, and the `cattr_*` spellings of the same macro) is now
  indexed on BOTH tracks — the class-object accessor and, unless told
  otherwise, the instance accessor — honoring `instance_accessor:`,
  `instance_reader:` and `instance_writer: false`, since inventing an
  accessor the macro suppressed would hide a real `NoMethodError`. The
  name appeared zero times in `index.rs` before this.
  **Additive only, deliberately: the arm records the accessors and
  leaves the class exactly as open as it was.** Closing it was the first
  attempt and was measured and reverted the same day — on discourse,
  `TopicQuery`'s only class-body opener is
  `cattr_accessor :results_filter_callbacks`, so handling the macro
  closed the class and produced 28 new E0101 on methods that are real,
  installed from a plugin file by
  `add_to_class(:topic_query, :list_group_topics_assigned)`, which no
  index here can model. Closing a class adds no knowledge; it only
  unmasks what the index already cannot see. So the tests in
  `crates/itaruby_semantic/tests/mattr_accessor.rs` assert index CONTENT
  rather than diagnostics, the three public corpora move by exactly zero,
  and the price is pinned honestly in
  `testdata/mattr_accessor/typo_stays_silent_class_open.rb`: an
  instance-accessor typo stays silent (MRI raises) because the class
  stays open.

### Changed
- A project method's `sig { returns(X) }` now wins over its inferred body.
  Before, it was a fallback (bead ita-4xy): it was consulted only when body
  inference reached Unknown, so an inferred type such as `Ty::Str` beat the
  declaration and the consumer went silent. Now the declaration types the
  consumer, and a body that disagrees is accused as E0109 instead of quietly
  winning. `project_sigs`' precedence test (b) asserts both halves by name.
- Public-corpus baselines regenerated for the attributed-mixin family: rails
  1100 → 940 lines (166 → 6 errors, **0 new**), mastodon and discourse
  byte-identical — their files do not appear in the diff at all, which is the
  measurement that the mechanism is receiver-keyed rather than a blanket
  softening. The 160 removed lines are the two Thor builder false-positive
  families the ledger had already recorded as such. The ledger carries the new
  section with the pinned shas, the gate's own wall times and the new totals
  (**13 = 8 FP + 4 TP + 1 inconclusive**); the ceilings are unchanged and the
  reason is stated (a wall reading is machine load, not a criterion median).
  `./scripts/public-gate.sh` matches all three baselines exactly.
- Publishing hygiene for the public launch: workspace package metadata
  (license/repository/homepage) inherited by every crate, the project
  site linked from the README, local scratch paths reworded out of
  comments, and a NOTICE for the third-party diff hunks embedded in the
  bug-replay candidates corpus.

### Fixed

- `scripts/dev anchor` now runs the anchor the way AGENTS.md's block
  does (2026-09-21): from `~/Sites/personal-team/itaruby` on `work`
  (the checkout that holds the corpora map — `~/Sites/itaruby` has none
  and SKIPs both corpora while printing `PASS (incomplete)`), in a
  disposable detached worktree with the map copied in, under
  `PERF_COLUMN=ci`, and with the sha fetched from `$ANCHOR_REMOTE`
  (default `private`). The old verb moved `~/Sites/itaruby`'s HEAD,
  fetched `origin` — which on `work` is the public squash-rooted repo
  since the 2026-09-18 split and cannot carry this history (`fatal:
  invalid reference: <sha>`, measured twice) — and judged perf against
  the m5 dev column. `work` now carries the `private` remote.
- README's "Benchmarked against Sorbet" now states the annotation-free
  bench in both directions: the two rows Sorbet wins
  (`extend_singleton_typo`, `included_hook_class_method_typo`), the
  measured reason the blanket fix was reverted (216/0/12 false positives),
  the populations to index first, and the one Invariant #1 violation the
  bench found and that was fixed the same day.
- The singleton track files every method-defining form where it really
  lands, and one rails false positive goes with it. Four defects, found
  by review before the `Ty::Class` `NotFound` arm reports and each one a
  guaranteed invariant #1 violation the moment it does: inside
  `class << self`, `define_method` (block and argument spelling),
  `alias_method` and the `alias` keyword were filed on the INSTANCE
  track, where no singleton lookup ever looks and where they invent
  instance methods MRI does not have; a literal definer inside a `def`
  body registered NOTHING, so `def self.install;
  define_singleton_method(:ready?) { true }; attr_accessor :mode; end`
  left the class CLOSED without any of the names it installs
  (discourse's `GlobalSetting`); `send(:define_method, ...)` was not
  unwrapped in a def body although the core-pollution walker has
  unwrapped it since `definer_sources_named` was split; and an
  explicit-receiver literal (`Other.define_method(:x)`) produced no
  reason at all, leaving that class closed without the name — the shape
  behind rails' `ActionDispatch::Routing::RouteSet` E0101, a false
  positive this repository's own audit ledger had already recorded as
  one and which is now gone by correction (rails public baseline 1090 ->
  1089 lines; mastodon and discourse byte-identical). Attribution is by
  receiver and by whether `self` is provably the class: a `def self.x`
  body files the names, an instance body opens the class instead
  (`define_singleton_method` there lands on ONE object), a foreign
  constant receiver opens THAT class and never touches the enclosing
  one. Singleton residue re-measured with a probe built from this tree
  against the same probe on the parent revision: rails 42 (193),
  mastodon 0 (22), discourse 14 (605) — identical on both sides, so the
  flip stays blocked for the same reasons and nothing regressed.
  Two-sided: nine MRI-executed fixtures in `testdata/singleton_track/`,
  nine mutants (MUT-H..MUT-P) in `scripts/singleton-mutants.sh`, and the
  suite's MRI ground truth is now EXECUTED over all 39 fixtures instead
  of narrated in doc comments.
- E0108 no longer fires on a REFINED core operator — an invariant #1
  violation found by review and reproduced: `module IntPlus; refine
  Integer do def +(other) = "refined #{other}" end; end` + `using
  IntPlus` makes `1 + "s"` print `"refined s"` and exit 0 under MRI,
  and the checker accused it. A refinement creates neither a class
  fragment (`by_path`) nor a method-injection call (`core_mixin`), so
  every closed-world core lookup stayed conclusive; `index.rs` now
  collects refinements and `core_class_unpolluted` consults them, so the
  fix reaches every closed-world core lookup (E0101 included), not just
  E0108. Decisions, each with its own control: the mark is project-wide
  and ignores `using`'s lexical scope (tracking activation buys only
  false positives if the tracking is ever wrong, and there are zero
  `refine` calls across all four corpora); a target that cannot be named
  (`refine klass do`) stands EVERY core class down rather than none,
  because "some core class was refined, unknown which" is exactly the
  state where nothing is provable; and a named non-core target
  (`Foo::Integer`, or a project class) poisons nothing. Same silence for
  `refine ::Integer`, `refine(Integer)` and `refine Integer, &blk` — the
  last being free, since MRI rejects it with `ArgumentError: can't pass
  a Proc as a block to Module#refine`.
  A second review round measured three more clean-under-MRI shapes still
  accused, all fixed in one move: the collector is now `RefineScan`, a
  file-level prism `Visit` instead of an arm in the class/module-body
  walker, so a `refine` inside a METHOD body (`def self.install`),
  inside a `Module.new do ... end` block, or inside `module_eval` is
  seen; and the target is chased through constant ALIASES after the
  merge (`resolve_refined_core` + `expand_unresolved_alias_target`), so
  `I = Integer; refine I` marks `Integer`. `A = Array; refine A` still
  leaves `Integer + String` accusing — alias resolution is per-class,
  not a blanket.
  A third round closed the same hole in its other shape: an eval body.
  `Integer.class_eval("def +(o) = 'x'")` followed by `p 1 + "s"` prints
  `"x"` and exits 0 under MRI, and E0108 accused it — eleven such
  programs were measured accusing before this change, all now silent
  (`FileScan::note_opaque_eval`, `eval_polluted_core` /
  `eval_polluted_unknown`, consulted by the same
  `core_class_unpolluted`). The literal-receiver shape at toplevel or in
  a class body was already covered by `core_injection_call`'s
  project-wide `core_mixin`; what this adds is every contour that walk
  never visits — a method body, a block, a conditional — plus the two
  shapes a literal receiver hides: a receiver spelled as a constant
  ALIAS (`I = Integer; I.class_eval(...)`, chased in
  `resolve_eval_polluted_core`) and a receiver that cannot be named.
  What counts as a body nobody showed the checker: any positional
  argument to `class_eval`/`module_eval`/`instance_eval` (those three
  take a string and nothing else, so a literal, a heredoc, an
  interpolation or a variable are all bodies — and `instance_eval`
  really can define an INSTANCE method:
  `Integer.instance_eval("define_method(:+) { |o| 'ie' }")` prints
  `"ie"`), or a block on any of those or on
  `class_exec`/`module_exec`/`instance_exec`. The decisions, each with a
  control: a receiverless `class_eval <<~RUBY` resolves to its enclosing
  class (the Rails idiom), never to "unknown", so it poisons nothing
  when that class is a project class; an unnamable receiver with a
  STRING body (`klass.class_eval(str)`,
  `Object.const_get(x).class_eval(str)`) stands EVERY core class down,
  the `refined_unknown` decision again, while the same receiver with a
  BLOCK does not, because `x.instance_eval { ... }` is ordinary DSL code
  (25 sites in rails, 16 in discourse) that names no class at all; and
  `Array.class_eval(str)` leaves `Integer + String` accusing.
  `eval`/`Kernel.eval`/`binding.eval` with any argument stands every
  core class down: the string can define anything anywhere. E0108's
  locals map does not already cover that — it bails the scope it scans
  (`x = 1; eval("x = 'str'"); x + 1` was already silent), but two
  LITERAL operands need no local, and `eval(...); p 1 + "s"` accused.
  The price is measured and accepted: rails (62 `eval` sites with an
  argument, prism-counted) and discourse (120) carry the project-wide
  mark, and a block body that
  defines something else (`Integer.class_eval { def doubled = self * 2 }`)
  stops accusing — the same false negative the toplevel contour has
  always had — until round 6 keyed pollution by NAME and turned it into
  a true positive (see the entry above), which is why that test now
  reads `a_block_eval_body_that_defines_nothing_relevant_still_accuses`.
  Attributed afterwards rather than assumed: neither project had E0108
  alive BEFORE this change either — a `p 1 + "s"` probe added to each
  clone and checked with the parent revision's binary reports 0 E0108
  rows on all three public corpora, because `core_mixin` plus a project
  reopening of `Object`/`Kernel` already stood every core class down
  (mastodon, which has no unknown mark at all, is blocked by its
  reopening of `Numeric`). Parsing a literal eval body as a sub-program
  was then measured and rejected, see AGENTS.md's `Removed — do not
  reintroduce`. Eight new
  mutants (M21–M28) cover the collector, its fail-closed arms, the
  receiverless fallback and both new checker reads; M19/M20's anchors
  moved with `core_class_unpolluted`, whose two reads became three.

- `unresolved constant` (E0104) no longer fires inside a namespace that
  defines `self.const_missing`. Such a namespace autovivifies constants
  at runtime, so its surface is unknowable by construction and a
  diagnostic there reads absence of evidence as evidence of absence
  (invariant #1). Two halves, found separately: the QUALIFIED form
  (`Plugins::Markdown` where `Plugins` defines the hook), caught by the
  new inference bench as a live false positive on a program MRI runs
  clean; and the BARE form (`Widget` written inside the module that
  defines the hook), caught by review afterwards.
  The bare half is scoped by a measured fact about Ruby, not by
  reasoning: `const_missing` is called on the CREF, and only on the
  innermost one. With the hook on `Outer` and a bare `Widget` inside a
  nested `Outer::Inner`, MRI still raises
  `uninitialized constant Outer::Inner::Widget`. So the fix walks no
  cref chain and no ancestry — only the immediate lexical namespace —
  and it is suppression-only, never a new diagnostic.
  Six fixtures in `testdata/const_missing/`, each cross-checked against
  MRI in both directions (three exit 0 and are silent, three raise and
  still warn on the same line), plus
  `scripts/const-missing-mutants.sh`: MUT-A cuts the suppression and the
  false positive returns, MUT-B stops checking whose hook it is and both
  scope controls go silent, MUT-C cuts the bare-reference branch and
  only that false positive returns. `check.rs` is proved byte-identical
  after each.

- `scripts/instrument-mutants.sh` could not be trusted twice in a row.
  The gate passes a fixed lab path, so runs accumulated into it and the
  `replay-run-isolation` case failed on every invocation after the
  first; the lab is now recreated fresh at the start of each run. And a
  relative `INSTRUMENT_MUTANTS_LAB` resolved differently inside each
  case, which made every case report "did not reproduce" from an empty
  witness — indistinguishable from a passing instrument; it now fails
  closed with a named reason instead.

- The evidence instruments no longer lie about what they measured. Three
  defects, all live and silent until 2026-09-17, all in the scripts that
  produce the evidence the gates read:
  `scripts/gauntlet-gates.sh` printed `FAIL cargo build --release` and
  then ran every binary-consuming gate (mutation probe, corpus diff,
  navigation oracle, public corpus) against whatever stale
  `./target/release/ita` was on disk; it now stops at the failed build.
  `scripts/bug-replay/replay.sh` appended every invocation into one
  `results/<id>.jsonl` — the file held 33 lines for 10 unique pairs, with
  one id carrying verdicts from two different days, so a previous run's
  MISS read as today's recall; each invocation now owns
  `results/<run-id>/` with a `manifest.json` pinning the source sha, the
  tree's dirty state and the binary's SHA-256. And both `replay.sh` and
  `scripts/bug-replay/selftest.sh` built with a bare
  `cargo build --release`, which on a machine with a global
  `build.target-dir` writes somewhere other than the `$ROOT/target/release/ita`
  they then execute (`selftest.sh` skipped the build entirely when a
  binary already existed, while still printing "built from a checked
  cargo build --release"); both now build `--locked --target-dir
  "$ROOT/target"`, checked, before any capture.
  Proved two-sidedly by the new `scripts/instrument-mutants.sh`
  (gate c2b): each defect is re-injected as a mutant and must reproduce —
  the stale binary records its own execution, two runs collapse into one
  file, the unpinned build measures the stale binary — while the shipped
  scripts stay clean, with a `cmp`-style guard failing any mutation that
  did not apply and a positive control proving the harness itself is not
  blind.

- Open-class reasons now carry a precedence: `AbstractRaise` (the `raise
  NotImplementedError` stub idiom) is the WEAKEST reason and is replaced
  by any later, stronger one — a class-body delegate loop, `eval`/`send`,
  `method_missing`, a gem reopening. First-reason-wins let a class whose
  body opened with a raise stub and later looped
  `%i[...].each { delegate ..., to: :@lookup }` (Forwardable defines real
  methods at load time) masquerade as a pure abstract stub, so the
  abstract-raise lookup softening below turned 14 delegated names into 23
  false E0101s across discourse's `script/import_scripts/*` importers
  (measured on the pinned discourse sha before the precedence fix; the
  false positives never entered a baseline). The precedence applies at
  fragment recording, fragment merge, and both reopen force-open sites,
  and is pinned by `testdata/class_body_block/` (loop silent, loop-less
  control still accuses, and the raise-first/loop-after shape silent
  under the combined softening and firing under the precedence mutant).
- `undefined method` (E0101) silence around the abstract-raise idiom
  (`raise NotImplementedError` in a base method) is no longer blanket. A
  base class carrying the stub, and every lookup through it, used to be
  inconclusive no matter what; now the stub class is treated as closed
  for instance lookups — its own methods resolve (and arity-check, with a
  shadowed stub skipped when any descendant redefines the name) — and a
  resulting `NotFound` softens to inconclusive only when a member of the
  RECEIVER's subtree provably defines the name (`abstract_family_defines`:
  keys on the method name and the structural descendant set; pass-through
  only for members open solely via their own raise stub; any other open
  member, a `method_missing` member, an open mixin, or an
  unresolved/declared-external link under the receiver keeps silence).
  Measured: corpus-c +1 true positive (audited by reading the flagged
  code; hash `33aded51a652e5b7` reported for the ratchet owner),
  discourse +3 true positives (audited: `BulkImport::VBulletin5` x2,
  `BulkImport::Base` x1 — delegated names absent repo-wide), rails and
  mastodon byte-for-byte unchanged (the pinned rails sha already carries
  the upstream fix behind this idiom, and `Tags::SearchField`'s own
  ancestry keeps open helper modules, so the historical NameError stays
  correctly inconclusive there), fixture corpus: 9 shapes, two-sided
  under mutant.

- Top-level constant writes in cbase form (`::X = value`) are now indexed
  for resolution. The write arm previously only harvested the bare
  `X = value` shape and multi-segment `A::B = value` qualified writes, so
  a `::DB = connection` in one initializer left every later read of `DB`
  (bare or cbase) flagged as unresolved (E0104). The read side's
  unresolved-owner fallback also now keys single-segment cbase references
  by their simple name, matching how top-level constants are stored.
- Reads of a constant in the branch that only runs after `defined?(Const)`
  proved it exists no longer warn as unresolved (E0104): the then-branch
  of `if defined?(X)` / `defined?(X) ? X : fallback` and the else-clause
  of `unless defined?(X)`. Suppression is keyed to the exact guarded
  constant and scoped to exactly that branch — the opposite branch and
  any other constant still warn. Combinator predicates
  (`defined?(X) && y`) are deliberately not handled yet.
- `undefined method` (E0101) false positives from a dynamic-receiver
  `include`/`extend`/`prepend` — `builder_class.include(ActionMethods)`
  where the receiver is a local variable, invisible to static ancestry,
  but the mixed-in module is a literal constant. A `NotFound` method
  lookup now softens to inconclusive when the method name is directly
  defined by such a dynamically-mixed module, tracked separately for
  the instance (`include`/`prepend`) and singleton (`extend`) dispatch
  tracks and keyed only on the method name — never on the receiving
  class's identity or name, so it cannot resurrect a name-heuristic false
  negative. Measured against five real corpora: 41 rails + 7 discourse
  sites silenced, zero new diagnostics anywhere.
- `undefined method` (E0101) false positives from `.extend(Module)` on an
  instance-variable receiver: the existing widening (receiver type ->
  Unknown after `.extend`) only applied to a local-variable receiver.
  An ivar's widening now survives across method boundaries (any method
  can reassign an ivar, and the class's own `.extend` call is commonly
  in a different method than the later read — e.g. a test's `setup` vs.
  its `test_*` methods), and fires unconditionally rather than gated on
  closed-world mode: it can only ever suppress a diagnostic, never
  fabricate one, so it must not depend on a mode most real corpora never
  enable.
- `undefined method` (E0101) false positives from a `def` inside a
  class-body `begin`/`rescue`/`else`/`ensure` block used as one
  statement among several: the walker indexed both arms of `if`/`else`
  but never descended into `begin`'s arms at all, so an alternative
  method definition living in `rescue` (or `else`/`ensure`) was invisible.
  Now walks every arm the same "conservative: walk every arm" way
  `if`/`else` already does — for `def`s, `CONST = ...` writes, and
  `require` calls alike, since the walk is the same general statement
  walk `if`/`else` uses, not a `def`-only special case.

### Known gaps

Recorded because they were measured and left open, not because they are
scheduled. Both are characterized — as CURRENT behavior, never desired —
in `crates/itaruby_semantic/tests/singleton_lookup.rs`, so the day one
closes, a test says so.

- Two certain `NoMethodError`s on the singleton track go unreported: a
  typo on a method an `extend`ed module puts on the class object, and a
  typo on a class method a Rails concern injects through
  `def self.included(base); base.extend(ClassMethods); end`. Both are
  rows in the inference bench, where Sorbet proves them and itaruby does
  not.
  An attempt to close them was built and measured on 2026-09-17, and
  **reverted**: making a `NotFound` on the singleton track a real
  diagnostic produced **+703 new diagnostics on rails** and **+4109 on
  discourse**, overwhelmingly false positives — `any_instance` from
  RSpec, `mattr_accessor` writers, gem class methods. Narrowing it to
  near-miss evidence (report only when a similar name is actually
  visible) still left 216 new on rails, 12 on discourse and 36 on
  mastodon. A false positive is worse than a miss, so the premise that
  this was an additive, low-risk change is disproven by measurement and
  the gaps stay open.

- An instance-accessor typo on a class whose only class-body call is
  `mattr_accessor`/`cattr_accessor` stays silent, because indexing that
  macro deliberately leaves the class open (see Added, above, and the
  28-site `TopicQuery` measurement that made closing it unacceptable).
  The index does hold the right accessor names; spending them as a
  diagnostic is gated on class openness, which is a separate problem.

## [0.1.0] - 2026-08-25

### Added

- `ita` binary (Rust) with `check` and `server` subcommands: an
  inference-first Ruby type checker in the style of ty/Pyrefly rather than
  Sorbet, parsing via `ruby-prism` and checking with an incremental
  (salsa-based) query engine.
- `ita check`: whole-project type checking with human-readable output, plus
  machine-readable `--format=json` and `--format=agent` modes
  (newline-delimited JSON on stdout, one object per diagnostic with path,
  line, column, code, severity, and message; stable ordering; exit code
  mirrors diagnostic count).
- `ita server`: a real-time LSP server, one process per workspace folder, so
  multiple projects opened in the same editor window never share type
  information. Declaration sources (`db/schema.rb`, `db/structure.sql`,
  Tapioca RBIs under `sorbet/rbi`) are discovered once and shared between
  `check` and `server`. Files outside a server's own workspace root are
  ignored for diagnostics rather than merged into the wrong project.
- Push diagnostics (`textDocument/publishDiagnostics`) and pull diagnostics
  (`textDocument/diagnostic`, LSP 3.17) from the same underlying analysis.
- Go-to-definition: `ita definition <path>:<line>:<col>` on the CLI and
  `textDocument/definition` over LSP, including through `super` calls and
  `define_method` blocks.
- Hover with inferred types: `ita hover <path>:<line>:<col>` on the CLI and
  `textDocument/hover` over LSP, showing a short type and, for resolved
  method calls, the signature and definition site.
- Sorbet interop: inline RBS sig comments (`#: (Integer) -> String`) checked
  against inferred argument and return types, and lazy loading of Tapioca
  RBIs (`sorbet/rbi/`) so gem and core-class ancestry stay accurate without
  a full eager parse.
- Schema-aware checks: `db/schema.rb` and `db/structure.sql` are read as
  declaration sources, so an assignment of a literal to a column whose
  schema type can't hold it is flagged (E0106).
- `ruby-lsp-itaruby`: a ruby-lsp addon gem that registers itaruby as a
  diagnostics formatter, backed by a persistent per-workspace `ita server`
  process it speaks LSP to, so diagnostics arrive on pull instead of
  shelling out to `ita check` per request. Definition and hover are served
  by `ita server` to editors that connect to it directly; routing them
  through ruby-lsp's own listeners is not part of this release.
- A reference VS Code extension (unpublished, local install only) for
  editors that do not run ruby-lsp.
- A zero-false-positive design goal (Invariant #1): when a type cannot be
  proven, itaruby stays silent instead of guessing — an unproven type never
  produces a diagnostic.

[0.1.0]: https://github.com/aryrabelo/itaruby/releases/tag/v0.1.0
