# Public-corpus baselines — audit ledger & provenance

These files are the expected-forward state for `scripts/public-gate.sh`'s
drift check against public Ruby codebases (four Rails apps since
2026-09-02; zammad and Homebrew/brew since 2026-10-19). They are
**generated measurements, not claims about correctness**.

## ⚠️ The error sets are DRIFT DETECTORS, NOT a claim of truth

Each `<id>.jsonl` is the raw `ita check <clone> --format=json` output
(the `path` field stripped of its clone root and replaced with `<id>/`),
sorted and deduped. The gate fails when the current run's set differs by a
single line — new or gone.

The ledger now records source audits, including the 13 previously unclassified
instances audited on 2026-09-17 against the pinned public clones. AGENTS.md's
corpus rule requires a diagnostic to be proven a true positive by reading the
flagged code before it can be claimed. These 176 error lines (173 at first
generation, +3 audited additions on 2026-09-03) are **not 176 true errors**:
the ledger includes known false positives and an inconclusive external-gem
call. The launch bar ("winning on true errors found") must **not** be claimed
from the raw totals. A wrong diagnostic that enters a baseline stays green
forever; recording a verdict here does not repair the checker or baseline.
As of the **2026-09-19 wave-2 regeneration** the baseline holds
**4 errors = 0 FP + 4 TP** (rails 1, mastodon 0, discourse 3) — every false
positive the ledger had recorded on the public corpora is now closed;
the totals above are the 2026-09-02 history, and the regeneration sections
record what moved — the 160 builder false positives are gone.

Warnings are a separate gap (the external-declaration gap, bead ita-10d);
they are ceilings, not truth claims, and this ledger concerns **errors only**.

## Provenance

Generated 2026-09-02, machine m5 (Apple M5), release binary at commit
ed3a06d (`cargo build --release`, exit 0). Shas pinned from
`git ls-remote <url> HEAD` the same day.

| id | pinned sha | .rb files | errors | warnings | ita wall |
|----|-----------|-----------|-------:|---------:|---------:|
| rails | `3df2cbea2027026a29edb92cbb7e336a63e35444` | 3459 | 167 | 925 | 1.83 s |
| mastodon | `171438e185139efd68df7245f39f57c880dceff6` | 3262 | 0 | 986 | 0.79 s |
| discourse | `dd4cc4f4cc5aa73d8eb8efc3c154f4e139ff6052` | 11837 | 6 | 1890 | 7.67 s |
| gitlab-foss | `4a42053c3a8274a18d5d71fff2f88ba23e5a69e9` | (not cloned) | — | — | — |

gitlab-foss stays absent by design on this machine (multi-GB clone; disk).
Generate its baseline and ceiling on a disk-capable machine.

### Regeneration 2026-09-03 (reason precedence + abstract-raise softening)

All three regenerated on m5 at working tree HEAD `0e64c5e` plus the
uncommitted abstract-raise softening and the open-reason precedence fix
(`AbstractRaise` is the weakest open reason — first-reason-wins previously
let an earlier raise stub swallow a later class-body delegate loop, which
measured 23 false E0101s on discourse's importers and was reverted before
ship). rails and mastodon match their prior baselines byte-for-byte in
content (sort-order flips only). Only discourse gains lines: 6 -> 9
errors, warnings unchanged.

| id | pinned sha | errors | warnings | ita wall |
|----|-----------|-------:|---------:|---------:|
| discourse | `dd4cc4f4cc5aa73d8eb8efc3c154f4e139ff6052` | 9 | 1890 | 8.3 s |

### Regeneration 2026-09-17 (concern `class_methods do` defines `ClassMethods`)

rails only, and only DOWNWARD: 1092 -> 1090 lines, both removed lines the
same false positive —
`E0104 unresolved constant ConcernTest::Baz::ClassMethods` at
`activesupport/test/concern_test.rb:81` and `:87`. The constant really
exists at runtime: `Baz` uses `class_methods do ... end`, and
`ActiveSupport::Concern#class_methods` `const_set`s `ClassMethods` on the
concern. Rails' own passing tests assert exactly that — the same file's
`test_class_methods_are_extended` (`:78-82`) and
`test_class_methods_are_extended_when_prepended` (`:84-88`) both compare
`ConcernTest::Baz::ClassMethods` against the includer's singleton
ancestors. Indexing the block spelling registers the constant, so the two
warnings are gone by correction, not by suppression. mastodon and
discourse are byte-identical. Errors unchanged on all three; this touches
warnings only.

| id | pinned sha | lines | errors | warnings | ita wall |
|----|-----------|------:|-------:|---------:|---------:|
| rails | `3df2cbea2027026a29edb92cbb7e336a63e35444` | 1090 | 167 | 923 | 1.4 s |

### Regeneration 2026-09-18 (literal definers inside a `def` body)

rails only, and only DOWNWARD: 1090 -> 1089 lines, the removed line the
false positive this ledger already recorded as one —
`E0101 undefined method \`_routes\` for \`ActionDispatch::Routing::RouteSet\``
at `actionpack/lib/action_dispatch/routing/route_set.rb:628`. The receiver
there is `helper_module`, the anonymous `Module.new` of `:550` captured at
`:619`, not a RouteSet; the checker was resolving lexical `self`. It goes
silent because `def generate_url_helpers` (`:547`) is an INSTANCE method
whose body carries literal `define_method` calls: `self` is not provably
the class there, so RouteSet now fails closed (open) instead of being
judged against a surface the walker cannot attribute. Gone by correction,
not by suppression.

mastodon and discourse are byte-identical, and the 548f2b8 parent
reproduces all three committed baselines exactly (0 new, 0 gone) — the
measurement is a comparison between two builds in one window, not a
reading of one.

| id | pinned sha | lines | errors | warnings | ita wall |
|----|-----------|------:|-------:|---------:|---------:|
| rails | `3df2cbea2027026a29edb92cbb7e336a63e35444` | 1089 | 166 | 923 | (not timed — measured on a loaded machine) |

### Regeneration 2026-09-19 (re-pin ~2.5 weeks forward)

All three corpora re-pinned to their default-branch HEAD of 2026-09-19 and
every baseline regenerated against the new revision in this commit. Measured
on m5 (Apple M5), release binary at commit `b4acee4` (`cargo build --release`,
exit 0, `CARGO_TARGET_DIR` pinned to the worktree). The canonical clones were
NOT moved — the re-pinned revisions were measured in linked `git worktree`s
(`rails-head`/`mastodon-head`/`discourse-head`), and `scripts/public-gate.sh`
now verifies each declared tree's HEAD against the pinned sha fail-closed, so
a re-pin cannot silently measure the revision it meant to replace.

| id | pinned sha | .rb files | lines | errors | warnings | ita wall |
|----|-----------|----------:|------:|-------:|---------:|---------:|
| rails | `6610cb45b39b6a2c1f260f90bbe920b5899f844b` | 3464 | 1100 | 166 | 934 | 1.5–1.7 s |
| mastodon | `2c92a56e5d0fb490cc2e49a0dd9652499000fcb4` | 3266 | 986 | 0 | 986 | 0.4–0.7 s |
| discourse | `eff621544daf344ce70e470b7f54f27bc75b68d9` | 12280 | 1936 | 7 | 1929 | 5.3–6.6 s |

Ceilings tightened to wall x1.5: rails 3 s (was 3), mastodon 2 s (was 2),
discourse **10 s (was 16)** — the corpus is measurably faster now than the
2026-09-02 anchor, and slack is debt (AGENTS.md).

**Drift vs the 2026-09-02 baselines, classified by `scripts/public-drift-attrib`**
(moved = same `path`+`code`+`message`, only `line` changed — a file grew under
the diagnostic, not a detection change; real = a diagnostic newly emitted or no
longer emitted):

| id | new | gone | moved (line shift) | real new | real gone |
|----|----:|-----:|-------------------:|---------:|----------:|
| rails | 180 | 169 | 168 | 12 | 1 |
| mastodon | 2 | 2 | 2 | 0 | 0 |
| discourse | 364 | 327 | 289 | 75 | 38 |

The raw drift looks large (994 of 1231 total new/gone lines) but is almost all
files moving under the diagnostics. At ERROR severity the real drift is tiny:
**0 new errors, 2 gone errors**, both discourse false positives now silent —
`create_extralite_db` on `ForkedMultiDbWriter` and on `SingleWriter` (the
top-level-helper-through-Object resolution). Everything else in the real-drift
columns is E0104 warnings (the external-declaration gap, ita-10d — ceilings,
not truth claims). rails 166 → 166 errors, discourse 9 → 7, mastodon 0 → 0.

New error totals: **173 = 168 FP + 4 TP + 1 inconclusive** (was 175 = 170 FP +
4 TP + 1 inconclusive; the two removed lines were false positives). The
per-family verdicts in the table below were audited on the 2026-09-02 pins and
are unchanged in content on the new pins — the surviving families' lines only
shifted, verified mechanically by the classifier — so their internal line-refs
are as-of that audit and move a few lines on the re-pin (e.g. `Blog::Post`
`naming_test.rb:328`→`:333`, `BulkImport::Base` `base.rb:1512`→`:1510`).

**gitlab-foss cost (measured 2026-09-19, read-only, NOT adopted — the owner
decides whether it enters):** a `git clone --depth 1` of today's master
(`ec664686`) is ~1.2 GB on disk (working tree ~1.0 GB + `.git` 214 MB) with
55,037 `.rb` files; `ita check` over it ran in **18.4 s** (→ ceiling ~28 s at
x1.5) and emitted 17,545 diagnostics (59 errors, 17,486 warnings, all
unaudited). A `--filter=blob:none` full-history clone was not run (no fresh
clone taken this session); the depth-1 footprint above is the disk budget a
judged gitlab-foss would need. The public declaration and the SKIP stay as
they are.

### Regeneration 2026-09-19 (attributed-mixin family: rails 166 → 6)

All three baselines regenerated at commit `bddae94` (the attributed-mixin
family — the "key on the receiver, never on a name" rule in AGENTS.md) on m5
(Apple M5), release binary built from that commit (`cargo build --release`,
exit 0, `CARGO_TARGET_DIR` pinned to the checkout). Same pinned revisions as
the re-pin above, so this is a detection change measured against a fixed tree,
not a re-pin.

| id | pinned sha | lines | errors | warnings | ita wall |
|----|-----------|------:|-------:|---------:|---------:|
| rails | `6610cb45b39b6a2c1f260f90bbe920b5899f844b` | 940 | 6 | 934 | 1.7 s |
| mastodon | `2c92a56e5d0fb490cc2e49a0dd9652499000fcb4` | 986 | 0 | 986 | 0.7 s |
| discourse | `eff621544daf344ce70e470b7f54f27bc75b68d9` | 1936 | 7 | 1929 | 6.8 s |

rails only, and only DOWNWARD: 1100 → 940 lines, **160 errors gone, 0 new** —
and 0 new on the other two as well, whose files are **byte-identical**, which
is the measurement that the mechanism is keyed on the receiver rather than a
blanket softening of every dynamically-mixed module. All 160 were already
recorded in this ledger as false positives: the two Thor builder families,
`Rails::PluginBuilder` (86) and `Rails::AppBuilder` (74), closed by opening the
class the mixin call's receiver provably names. Both audit rows below are now
marked closed; nothing else in the table moved.

New error totals: **13 = 8 FP + 4 TP + 1 inconclusive** (rails 6, mastodon 0,
discourse 7). The ceilings are unchanged at the re-pin's wall ×1.5 (3 s / 2 s /
10 s): the times above are the gate's own run, the mechanism adds no measurable
wall time, and the wall column is a machine-load reading, not a criterion
median — a tightening from it would be a fabricated measurement.

### Regeneration 2026-09-19 (wave 2: five fail-closed suppressions, rails 6 → 1)

All three baselines regenerated at commit `600bc36` (wave 2's five fail-closed
suppressions: the load-hook installs read by name, the attributed-mixin
receivers, and the three in `check.rs`) on m5 (Apple M5), release binary built
from that commit (`cargo build --release`, exit 0, `CARGO_TARGET_DIR` pinned to
the checkout). Same pinned revisions as the re-pin above, so this is a
detection change measured against a fixed tree, not a re-pin.

| id | pinned sha | lines | errors | warnings | ita wall |
|----|-----------|------:|-------:|---------:|---------:|
| rails | `6610cb45b39b6a2c1f260f90bbe920b5899f844b` | 935 | 1 | 934 | 1.4–2.2 s |
| mastodon | `2c92a56e5d0fb490cc2e49a0dd9652499000fcb4` | 986 | 0 | 986 | 0.4–0.9 s |
| discourse | `eff621544daf344ce70e470b7f54f27bc75b68d9` | 1932 | 3 | 1929 | 6.4–7.9 s |

**Zero new lines on every repo** — the phase removed false positives without
adding a single one, which is the property that matters. The 4 remaining errors
are all true positives already recorded above (rails `route_set_test.rb:18`;
discourse `vbulletin5.rb:77,91` and `base.rb:1510`), so the public corpora now
hold **0 FP**, down from the 8 the ledger had accumulated. All seven audit rows
whose lines this regeneration removes are marked CLOSED above.

**Bead D closed by measurement, not by argument.** `vbulletin3.rb:1339` (E0102,
`postprocess_post_raw`) was D's acceptance criterion — the arity-ambiguity rule.
`git log -S vbulletin3 -- scripts/public-baseline/discourse.jsonl` shows it
entered the baseline only at `0e64c5e` and leaves it here: the sibling
suppressions (C/E/F) closed it, so D has no acceptance left on the pinned
corpora and is dropped exactly as bead A was. The rule it carried stays unbuilt
until a corpus shows the shape.

**The wall numbers were taken twice, and the first pass was noise.** The run
that produced this regeneration measured rails at 3.420 s and discourse at
24.046 s — both over their ceilings — on a machine whose load average was 8.8
and climbing past 22 (the fleet runs several agent sessions here). A same-window
A/B of the two binaries, five alternating runs each, gave rails median
**1.544 s (wave 2) vs 1.606 s (parent `a0492ad`) — 0.96x, no regression** — while
the same binary ranged 1.39–3.67 s across five runs. This is AGENTS.md's rule
("a perf ceiling measured on a loaded machine is not a measurement") demonstrated
on this very gate: the ceilings are wall ×1.5 of a quiet measurement, and this
machine's noise is ×2, so **the public gate's time verdict is flaky under fleet
load** and its red must be re-measured with the parent in the same window before
it is believed. The ceilings are unchanged: re-deriving them from a loaded run
would be the fabricated measurement the re-pin section already refuses.

## Audit ledger (errors)

Every error line is grouped by family — `code` and the receiver class taken
from the message (`E0101`/`E0104`: `for \`X\``), or the method name for
`E0102`. Verdicts below are source-reading conclusions, not runtime verification.
The 2026-09-17 audit classified 13 previously blank instances: **1 true positive,
11 false positives/correct-silence cases, 1 inconclusive**. Two of the 11 are
intentional negative tests: their exceptions are real and expected, not bugs.
Paths in each row are relative to that row's pinned public repository. The baseline
JSONLs were read only; no checker, build, test, or dependency installation was run;
the existing 160 builder-FP and 3 bulk-import-TP verdicts are unchanged.

| id | family (code + receiver) | count | verdict |
|----|---------------------------|------:|---------|
| rails | E0101 `Rails::PluginBuilder` | 0 (was 86) | **known FP family — Thor builder `method_missing` (docs/engineering-history.md §H), not a true positive**; CLOSED 2026-09-19 by the attributed-mixin family — the receiver the `include` names is opened, so the whole family is silent (0 new errors on the three corpora) |
| rails | E0101 `Rails::AppBuilder` | 0 (was 74) | **known FP family — Thor builder `method_missing` (docs/engineering-history.md §H), not a true positive**; CLOSED 2026-09-19 by the attributed-mixin family, same mechanism as `Rails::PluginBuilder` above |
| rails | E0101 `LazyLoadHooksTest::FakeContext` | 0 (was 3) | **CLOSED 2026-09-19 by wave 2's fail-closed suppressions** — the load-hook installs are read by name, so the three sites are silent; false positive / correct silence — `activesupport/test/lazy_load_hooks_test.rb:131-137` installs `first_wrestler` via the class hook; `:160-174` installs `second_wrestler` only on `context` (valid at `:174`, intentionally absent on the fresh instance inside `assert_raises NoMethodError` at `:168-170`); `activesupport/lib/active_support/lazy_load_hooks.rb:101-110` dispatches through `class_eval` / `instance_eval`. |
| rails | E0101 `ActionDispatch::Routing::RouteSet` | 0 (was 1) | false positive, FIXED 2026-09-18 and removed from the baseline — `actionpack/lib/action_dispatch/routing/route_set.rb:628` calls `helper_module._routes`, not a RouteSet instance: `Module.new` at `:550`, `helper_module = self` at `:619`, singleton `_routes` at `:599`, and proxy reader at `:561-564` supply the method and return the captured route set. The enclosing `def generate_url_helpers` (`:547`) is an instance method carrying literal `define_method` calls, so RouteSet now fails closed instead of being judged. |
| rails | E0101 `ActionDispatch::Routing::Endpoint` | 0 (was 1) | **CLOSED 2026-09-19 by wave 2's fail-closed suppressions** — false positive — `actionpack/lib/action_dispatch/routing/endpoint.rb:11-15` defaults `rack_app` to the endpoint, but `rack_app.is_a?(Class) && rack_app < Rails::Engine` short-circuits for that instance; the comparison is for a class-valued rack app, using inherited `Module#<`, not `Endpoint#<`. |
| rails | E0101 `ActionDispatch::Routing::RouteSetTest::SimpleApp` | 1 | true positive (dormant test helper) — `actionpack/test/dispatch/routing/route_set_test.rb:12-20` defines an Object subclass with no mixins/accessor: initialization stores `@response` at `:14`, but `call` bare-sends `response` at `:18`; dispatching this Rack app would raise `NoMethodError`. Uses at `:26-34,55-72` register routes/check helpers rather than dispatching, so those assertions do not exercise the defect. |
| rails | E0101 `Blog::Post` | 0 (was 1) | **CLOSED 2026-09-19 by wave 2's fail-closed suppressions** — false positive — the instance send at `activemodel/test/cases/naming_test.rb:328` is provided by `activemodel/test/models/blog_post.rb:8-9` extending `ActiveModel::Naming`; its `extended` hook at `activemodel/lib/active_model/naming.rb:263-266` delegates instance `model_name` to the class, whose method is at `:280`. |
| mastodon | (no errors) | 0 | — |
| discourse | E0101 `ForkedMultiDbWriter` | 0 (was 1) | false positive, GONE from the 2026-09-19 baseline — no longer emitted at `eff62154` (the top-level `create_extralite_db(path, initialize: false)` at `migrations/tooling/scripts/benchmarks/write.rb:27-36` now resolves through Object's private instance methods for the `:107` subclass), so removed by correction, not suppression. |
| discourse | E0101 `Migrations::Conversion::Base` | 0 (was 1) | **CLOSED 2026-09-19 by wave 2's fail-closed suppressions** — false positive / correct silence — `migrations/core/lib/migrations/conversion/base.rb:13-16` calls `setup` only inside `if respond_to?(:setup)`; the base has no setup and skips it, as does the concrete subclass at `migrations/converters/lib/migrations/converters/discourse/converter.rb:6-12`; this is an optional hook, not an unguarded missing-method call. |
| discourse | E0101 `SingleWriter` | 0 (was 1) | false positive, GONE from the 2026-09-19 baseline — no longer emitted at `eff62154` (same top-level-helper resolution as `ForkedMultiDbWriter`; the `:54` Object subclass reaches `:27-36` with no receiver), so removed by correction, not suppression. |
| discourse | E0102 method `postprocess_post_raw` | 0 (was 1) | **CLOSED 2026-09-19 by wave 2 — this was bead D's acceptance criterion, closed by its sibling beads (C/E/F), which is why D is dropped by measurement rather than built** — false positive — `script/import_scripts/vbulletin3.rb:1339` supplies two arguments to its own two-argument definition at `:1563`; that script requires `base` at `:4` and defines `ImportScripts::VBulletin` at `:20`. The separate v4 entrypoint `script/import_scripts/vbulletin.rb:21,884` reuses the class name with a one-argument method, but is not loaded by the v3 entrypoint; merging their signatures invents the arity error. |
| discourse | E0102 method `can_edit_tag?` | 0 (was 1) | **CLOSED 2026-09-19 by wave 2's fail-closed suppressions** — false positive / correct silence (intentional negative test) — `spec/lib/guardian/tag_guardian_spec.rb:98-100` deliberately omits the required tag inside `expect { ... }.to raise_error(ArgumentError)`; `lib/guardian.rb:34` includes `TagGuardian`, whose `lib/guardian/tag_guardian.rb:18` requires one argument. The exception is the asserted behavior, not a defect. |
| discourse | E0102 method `body` | 0 (was 1) | **CLOSED 2026-09-19 by wave 2's fail-closed suppressions** — inconclusive (receiver-blind suppression candidate) — `lib/email/message_builder.rb:200-203` sends `body html` inside `Mail::Part.new`, while the enclosing builder's unrelated `body` at `:206` takes zero arguments. Missing evidence: the pinned mail gem's `Mail::Part`/`Mail::Message` constructor block-evaluation behavior and body setter arity; these dependency sources are not present in either audited clone, so source-only inspection cannot prove the DSL receiver/arity. |
| discourse | E0101 `BulkImport::VBulletin5` | 2 | true positive — proven by reading `script/bulk_import/vbulletin5.rb:77,91`; receiver `BulkImport::VBulletin5` has no `import_user_account_id`, no `create_oauth_records` (ancestry checked: `BulkImport::Base` — abstract-raise stub at `base.rb:409`, no later stronger open reason — then Object; no `def`/`attr_*`/`alias`/literal `define_method`/`method_missing`/`delegate`/`Forwardable` for either name anywhere in the repo) |
| discourse | E0101 `BulkImport::Base` | 1 | true positive — proven by reading `script/bulk_import/base.rb:1512`; `process_user_stat` bare-sends `user_email` with no local of that name in scope, and receiver `BulkImport::Base` has no `user_email` (ancestry checked: no written superclass → Object, no mixins; no `def`/`attr_*`/`alias`/literal `define_method`/`method_missing` repo-wide) |
## Dark-census residue audit — 2026-09-20 (bead ita-tail follow-up)

The singleton census's post-tail residue (56/4/44 closed_notfound on
rails/mastodon/discourse, commit `d9a95f5`) was audited family by family:
51 families, 104 records, every representative site read at its byte
offset. Verdicts:

**True positives found in the wild (2 confirmed + 1 pending, ~6 sites):**

| family | verdict | evidence |
|---|---|---|
| `ColorMath::Converters#RuntimeError` (discourse, 4) | **TRUE POSITIVE — real bug in discourse** | `lib/color_math.rb:62`: `raise new RuntimeError("Hex color must be 6 characters")` — parsed as `raise(new(RuntimeError("…")))`; `RuntimeError` is a constant, not a method, so the validation branch raises NoMethodError instead of the intended message. Author meant `RuntimeError.new(...)`. |
| `RaisesNoMethodError#foobar_method_doesnt_exist` (rails, 1) | TRUE POSITIVE (by design) | `activesupport/test/autoloading_fixtures/raises_no_method_error.rb` — the fixture exists to raise NoMethodError. |
| `DiscourseAi::Completions::Llm#models_by_provider` (discourse, 1) | **SUPERSEDED — re-audited 2026-09-21 at the flip.** Previously classified as "census noise (instance-context call)" but re-examined as true positive: `llm.rb:79` sits inside `def valid_provider_models`, a SINGLETON method (class `<< self` block spans lines 20-150), so the bare call is on the class object. No `def self.models_by_provider` exists tree-wide; this is a real dead singleton method. |
| `DiscourseAi::Utils::DiffUtils#apply_hunk` (discourse, 3) | **SUPERSEDED — re-audited 2026-09-21 at the flip.** Previously classified as "census noise (instance-context call)" but re-examined as true positive: `ai_artifact.rb:72-74` receives a LOCAL `differ = DiscourseAi::Utils::DiffUtils` (a module object), so the call is on the class-object track and conclusive. No `def self.apply_hunk` on the module; this is dead code. |
| `DiscourseAi::Agents::General#id` (discourse, 1) | likely TRUE POSITIVE — re-verify at flip | `bot_controller.rb:136` `DiscourseAi::Agents::General.id`; no `def self.id` found tree-wide. Chain closed per census. |

**Populated — every one must stay silent; each names its bead (98 sites):**

| mechanism | families/sites | unlocking bead |
|---|---|---|
| class/def nested in method bodies/blocks: the walker stubs them WITHOUT their superclass (`class Foo < Rails::Railtie` inside a test method) — config/railtie_name/instance/attributes_for_inspect/model_name/fetch_data | ~20 | walker: process block-nested class/def defs (or mark their stubs open, fail-closed) |
| ActiveSupport core-ext on Class/Module/Object/Kernel: `descendants`, `module_parent(s)`, `module_parent_name`, `in?`, `silence_warnings` | 23 | lock-gated AS core-ext name inventory (mock-gate pattern) |
| `extend ActionView::Helpers::TextHelper` (declared-external module extended): `TextHelper#excerpt/truncate` | 12 | extend-into-declared-external ⇒ Inconclusive |
| gem-internal singletons with unmodeled `.with`: ExceptionWrapper/ExecutionContext/JSON::Encoding/SchemaReflection | 9 | same extend/ancestor-external blocker once stubs are fixed |
| `include Singleton` (+ ancestor `Rails::Railtie`): `Subscriber#instance`, `Foo#instance` | 7 | Singleton-instance softener, include-visible-gated |
| sclass-include mixin: `class << self; include Redisable` ⇒ bare `redis` in class methods | 4 | sclass-include filing on the singleton track |
| eval-built class surface: `AnonymousCache.__compiled_key_builder` built by `eval(method)` inside a method body | 5 | opaque-eval mark must fire for eval inside method bodies, not only class body |
| gem-namespace receiver: `QC#default_conn_adapter(=)` (queue_classic) | 4 | gem-namespace receiver ⇒ Inconclusive |
| `extend self` module surface: `Marshal70/71WithFallback#marshal_load` | 2 | extend-self filing |
| census attribution noise (wrong file/line/byte on duplicated records; `define_method`/`Class.new` block bodies): `send_shortcut=`, `description=`, duplicate variants of every `ok` record | ~10 + dupes | instrument bead: dedupe records by (file, byte), fix span/triple corruption, exclude non-lexical-self block bodies from the class-object walk |

**Verdict: the class-object E0101 flip is NOT shippable today.** 98 of 104
records are populated silence; flipping now would fire ~98 false positives —
the exact outcome the audit exists to prevent (invariant #1). The nine beads
above are each small, mechanical, and two-sided-provable; after them the
residue is the true-positive table above, and the flip converts the two
confirmed discourse/rails sites into diagnostics while the bench's two gap
rows (`extend_singleton_typo`, `included_hook_class_method_typo`) flip to
hits.

## Regeneration 2026-09-21 — the class-object E0101 flip

The class-object track's conclusive `MethodLookup::NotFound` became a
diagnostic (`crates/itaruby_semantic/src/check.rs`, the `Ty::Class` arm),
gated on `inconclusive_reason(c, true) == None` — the exact predicate the
dark census had been bucketing as `closed_notfound` while the arm was
silent. Twelve mechanisms landed first, each a NAMED open reason or an
indexed surface keyed on the receiver's own chain, and the census residue
| bead | mechanism | records closed (rails/mastodon/discourse) |
|---|---|---|
| ita-xta | `extend M` walks M's OWN ANCESTRY (`include`/`prepend`), and an OPEN ancestor there makes the surface unreadable rather than empty | 1 / 0 / 2 |

### NEW lines — 8 total; 7 true positives, 1 by-design fixture

**Rails:** 1 error (the `RaisesNoMethodError#foobar_method_doesnt_exist` fixture at `activesupport/test/autoloading_fixtures/raises_no_method_error.rb:4`, designed to raise `NoMethodError` — not a discovered defect).

**Discourse:** 7 errors — every one a true positive, read at its byte offset and proven to raise.

Tree-wide greps below are over the pinned `-head` clone, `--include=*.rb`,
for `def <name>` / `def self.<name>` / `attr_*` / `alias` / `alias_method`
/ `define_method(:<name>` / `define_singleton_method(:<name>` / `delegate`
/ `method_missing` on the receiver and every ancestor of its chain.

Per-mechanism, measured on the pinned `-head` clones:

| bead | mechanism | records closed (rails/mastodon/discourse) |
|---|---|---|
| ita-xta | `extend M` walks M's OWN ANCESTRY (`include`/`prepend`), and an OPEN ancestor there makes the surface unreadable rather than empty | 1 / 0 / 2 |
| ita-obx | the class-object chain continues `Class -> Module -> Object -> Kernel -> BasicObject`, so project reopenings of `Object`/`Kernel` (activesupport's `core_ext`) are read | 10 / 0 / 0 |
| ita-sgl | `include Singleton` installs `instance`/`_load`/`clone` on the includer's class object (receiver-keyed on the resolved ancestor `Singleton`, name-keyed on the three) | 5 / 0 / 0 |
| ita-blk | a `class`/`module` KEYWORD inside a class-body block is registered at its LEXICAL path, born open | 4 / 0 / 0 |
| ita-src | a BARE STUB whose name the project also writes as `class X` inside a string literal is opened | 1 / 0 / 0 |
| ita-qcn | `queue_classic` -> `QC` in `gem_namespace`'s override table (read out of the gem archive at 4.0.0) | 4 / 0 / 0 |
| ita-bgd | `BigDecimal` joins the bundled-gem Kernel table (`--disable-gems` cannot harvest it) | 4 / 0 / 0 |
| ita-dsm | `base.define_singleton_method(:x)` in a `self.extended(base)` hook installs on the extender's class object | 0 / 0 / 4 |
| ita-esc | a `self.extended(base)` hook whose `base` escapes the shallow walk (a nested block) is OPAQUE | 0 / 0 / (same 4) |
| ita-evb | a bare `eval(<string>)` in a METHOD body opens the enclosing class | 0 / 0 / 1 |
| ita-slf | an explicit `self` receiver inside a rebindable block is as unprovable as a receiverless one | 0 / 0 / 2 |
| ita-scl | `class << self; include M` files M on the SINGLETON surface | 0 / 1 / 0 |

### NEW lines — 8, every one a true positive proven by reading

Tree-wide greps below are over the pinned `-head` clone, `--include=*.rb`,
for `def <name>` / `def self.<name>` / `attr_*` / `alias` / `alias_method`
/ `define_method(:<name>` / `define_singleton_method(:<name>` / `delegate`
/ `method_missing` on the receiver and every ancestor of its chain.

| id | line | proof |
|---|---|---|
| rails | `activesupport/test/autoloading_fixtures/raises_no_method_error.rb:4` `undefined method \`foobar_method_doesnt_exist\` for class \`RaisesNoMethodError\`` | TRUE POSITIVE BY DESIGN — `class RaisesNoMethodError` (:3) has no superclass and no mixins; the fixture exists to raise `NoMethodError` when autoloaded. Tree-wide `foobar_method_doesnt_exist` -> only this line. |
| discourse | `lib/color_math.rb:62` `undefined method \`RuntimeError\` for class \`ColorMath::Converters\`` | TRUE POSITIVE, real bug — `raise new RuntimeError("Hex color must be 6 characters")` parses as `raise(new(RuntimeError("…")))`; arguments evaluate first, so `RuntimeError(...)` raises `NoMethodError` and the intended message never appears. `module ColorMath::Converters` (:35) is a single definition with no `extend`/`include`/`method_missing`; tree-wide `def (self\.)?RuntimeError` -> 0 hits. Author meant `RuntimeError.new(...)`. |
| discourse | `plugins/discourse-ai/app/controllers/discourse_ai/ai_bot/bot_controller.rb:137` `undefined method \`id\` for class \`DiscourseAi::Agents::General\`` | TRUE POSITIVE — `class General < Agent` (`lib/agents/general.rb:5`) defines only instance methods; `class Agent`'s `class << self` block spans `lib/agents/agent.rb:8-292` and contains NO `id`; the only `def id` is at :294, OUTSIDE the sclass, i.e. an instance method. No `extend`/`include`/`prepend`/`method_missing`/`alias` in `agent.rb` and no reopening of `Agent`/`General` anywhere; tree-wide `def self\.id\b\|define_singleton_method(:id\|define_method(:id` -> 0 hits. Reached on the fallback path when the post/topic carries no agent id or name. |
| discourse | `plugins/discourse-ai/app/models/ai_artifact.rb:72` `undefined method \`apply_hunk\` for class \`DiscourseAi::Utils::DiffUtils\`` | TRUE POSITIVE, dead code — `differ = DiscourseAi::Utils::DiffUtils` then `differ.apply_hunk(...)`; the receiver is a module object held in a local, so the class-object track is the right track. `module DiffUtils` is a pure namespace opened in three files (`lib/utils/diff_utils/{hunk_diff,simple_diff,safety_checker}.rb`) containing only the classes `HunkDiff`, `SimpleDiff`, `SafetyChecker`; no `def` on the module itself, no `extend`/`include`/`method_missing`/`define_method`/`delegate`. Tree-wide `apply_hunk` -> only these three calls plus a spec `describe ".apply_hunk"` whose subject calls `described_class.apply`. The real API is `DiffUtils::HunkDiff.apply` (`hunk_diff.rb:85`); `apply_diff` itself has zero callers. |
| discourse | `plugins/discourse-ai/app/models/ai_artifact.rb:73` (same) | same |
| discourse | `plugins/discourse-ai/app/models/ai_artifact.rb:74` (same) | same |
| discourse | `plugins/discourse-ai/lib/completions/llm.rb:79` `undefined method \`models_by_provider\` for class \`DiscourseAi::Completions::Llm\`` | TRUE POSITIVE, dead singleton method — `def valid_provider_models` (:75) sits inside `class << self` (:20-150), so the bare `models_by_provider` is a class-object call. Tree-wide `models_by_provider` -> only this line, no definition anywhere; no `extend`/`include`/`method_missing` in `llm.rb`. `valid_provider_models` has zero callers. |
| discourse | `plugins/discourse-subscriptions/app/serializers/discourse_subscriptions/payment_serializer.rb:33` `undefined method \`find\` for class \`DiscourseSubscriptions::User\`` | TRUE POSITIVE, masked by `rescue` — inside `module DiscourseSubscriptions`, `User` resolves lexically to `DiscourseSubscriptions::User`, a NAMESPACE MODULE (`app/controllers/discourse_subscriptions/user/{payments,subscriptions}_controller.rb:4 module User`), not `::User`. The plugin is a Rails Engine, so Zeitwerk sets that autoload and `Module#find` does not exist. Tree-wide: no `def self.find`, no `extend`, no `include`, no `method_missing` on it. MRI really raises; the `rescue StandardError -> nil` two lines down swallows it, which is why `PaymentSerializer#username` is always nil. |

### GONE lines — 30, every one a FALSE POSITIVE the wave repaired

All 30 are rails `E0104 unresolved constant` and all 30 are bead **ita-blk**:
the constant was defined by a `class`/`module` KEYWORD inside a class-body
block (`test "..." do class CallMeMaybe ... end end`), which the walker never
descended into, so the reference to it resolved to nothing. Registering the
definition at its lexical path makes the reference resolve. Representative
sites, one per file:

| file:line | constant |
|---|---|
| `actioncable/test/server/socket_test.rb:137` | `CallMeMaybe` |
| `actionmailer/test/base_test.rb:315,327,339,349,368,896,911,926,941,972,989` | `LateAttachmentMailer`, `LateInlineAttachmentMailer`, `LateInlineAttachmentAccessorMailer`, `LateInlineAttachmentMailer`, `LateAttachmentAccessorMailer`, `BeforeActionMailer`, `AfterActionMailer`, `DefaultInlineAttachmentMailer`, `FooMailer`, `DefaultFromMailer`, `MailerWithCallback` |
| `activejob/test/cases/serializers_test.rb:92,93` | `DummySerializerAlt` |
| `activerecord/lib/active_record/signed_id.rb:29` | `DeprecateSignedIdVerifierSecret` |
| `activesupport/test/autoloading_fixtures/raises_name_error.rb:4` | `FooBarBaz` |
| `activesupport/test/core_ext/module/concerning_test.rb:104,115` | `Foo::ClassMethods` |
| `railties/test/application/configuration_test.rb:3549` | `DummyDestroyAssociationAsyncJob` |
| `railties/test/application/url_generation_test.rb:37` | `MyApp` |
| `railties/test/command/base_test.rb:27,40,48,55,71,76,94,110,113` | `Rails::Command::{Hidden,Helpful,Nesting::Nested,CustomBin,LastSubcommand}Command` |
| `railties/test/railties/railtie_test.rb:37` | `FooBarBaz` |

No GONE line is a detection this wave lost: every one is a reference the
checker could not resolve because the walker had not read the definition.

## Regeneration 2026-10-05 — conflicting-superclass ambiguity became suppression

The drift entered on 2026-09-22 with `1341582` and went unseen until
2026-10-04: the CI public job piped `public-gate.sh` through `tee` under
GitHub's default step shell (`bash -e`, no `pipefail`), so `tee`'s zero
status masked the gate's non-zero result. Run `35762883001` (main at
`05a282e`) logged `RESULT: FAIL` and passed. The checked-build audit below
proves that the drift comes from checker source, not corpus movement. The
pinned clone trees were Rails `6610cb45b39b6a2c1f260f90bbe920b5899f844b`,
Mastodon `2c92a56e5d0fb490cc2e49a0dd9652499000fcb4`, and Discourse
`eff621544daf344ce70e470b7f54f27bc75b68d9`.

The endpoint `3f7592a` reproduced `rails.jsonl` exactly (906 lines) and
`mastodon.jsonl` exactly (986 lines). Each measurement was preceded by
`cargo build --release --locked` with its exit status checked and with
`CARGO_TARGET_DIR` inside the scratch worktree. The culprit is `1341582`
(`fix: keep the cbase marker on a harvested alias target`): the 33 Rails
lines and 13 Mastodon lines below are present in its parent's build and
absent from its own. Its parent `4981963` sits on the CI branch, which
forked at `b038ea9`, before `20a8204` (the class-object flip). That branch
therefore also lacks the flip's own changes: relative to the `3f7592a`
baseline its builds carry the 30 `ita-blk` false positives the flip
deleted and miss the flip's 1 E0101. Those 31 lines are branch content,
not drift, and the merges `5887580`/`6d04dc7` reunite them, which is why
`05a282e` reads 0 new / 33 gone. `60d8a06` (`test: ship the ancestry
controls and their mutation harness`) is not a second culprit: its parent
and its own checked builds measure the same. The mechanism is the
superclass reconciliation `1341582` brought into `index.rs`:
`resolve_const_segment` returns `ConstResolution::Ambiguous` when the
owner is in `ambiguous_ancestry` (or the lexical scope conflicts), and
`const_exists` treats `Ambiguous` as existence, so E0104 stays silent
instead of reporting a missing constant. This is suppression, not a source
change in either public clone.

### Rails GONE — 33 lines, 32 FALSE POSITIVES repaired + 1 unreachable reference

Every line is an E0104 warning. 32 name a constant that exists when the
pinned Rails application and its locked dependencies are loaded. The
33rd, `Dalli::Protocol::Binary`, names a constant that does NOT exist
under the lock, in a branch the lock never runs. No TRUE POSITIVE was
lost.

| file:line | constant | verdict and proof |
|---|---|---|
| `actionpack/test/dispatch/session/mem_cache_store_test.rb:42` | `Dalli::Client` | FALSE POSITIVE repaired — `dalli` 5.0.6 in Rails `Gemfile.lock`. |
| `activerecord/test/cases/dirty_test.rb:13` | `InTimeZone` | FALSE POSITIVE repaired — project file `activerecord/test/cases/helper.rb:38-51`, inherited from `ActiveRecord::TestCase`. |
| `activerecord/test/cases/attribute_methods_test.rb:21` | `InTimeZone` | FALSE POSITIVE repaired — same project helper and ancestor. |
| `activejob/test/cases/logging_test.rb:22` | `ActiveSupport::Logger::Severity` | FALSE POSITIVE repaired — the project loads Rails' logger severity module. |
| `guides/bug_report_templates/action_controller.rb:41` | `Rack::Test::Methods` | FALSE POSITIVE repaired — `rack-test` 2.2.0 is in Rails `Gemfile.lock`. |
| `actionpack/test/dispatch/session/mem_cache_store_test.rb:43` | `Dalli::DalliError` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:45` | `Dalli::Client` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:49` | `Dalli::DalliError` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:46` | `Dalli::DalliError` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:432` | `Dalli` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:436` | `Dalli::Protocol` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activerecord/test/cases/adapters/abstract_mysql_adapter/connection_test.rb:11` | `SQLSubscriber` | FALSE POSITIVE repaired — project file `activerecord/test/cases/helper.rb:20-36` defines it on the `ActiveRecord::TestCase` ancestor. |
| `activejob/test/cases/logging_test.rb:401` | `WARN` | FALSE POSITIVE repaired — `ActiveSupport::Logger::Severity` included at `:22` supplies the severity constants. |
| `activejob/test/cases/logging_test.rb:406` | `INFO` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:425` | `WARN` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:430` | `INFO` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:436` | `WARN` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:441` | `INFO` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:447` | `WARN` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:452` | `INFO` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:471` | `WARN` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:476` | `INFO` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:495` | `FATAL` | FALSE POSITIVE repaired — same included severity module. |
| `activejob/test/cases/logging_test.rb:500` | `ERROR` | FALSE POSITIVE repaired — same included severity module. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:23` | `Dalli::Protocol::Meta` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:26` | `Dalli::Protocol::Binary` | UNREACHABLE REFERENCE, not a runtime error — the line is the `else` arm of `if Dalli::VERSION >= "5."` (`:22`). The locked `dalli` 5.0.6 takes the `Meta` arm, and its gem ships only `protocol/meta.rb`, so `Binary` is absent under the lock but never evaluated. With a dalli older than 5 the arm runs and `Binary` exists. Silence loses no NameError. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:11` | `Dalli::Client` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `actionpack/test/dispatch/session/mem_cache_store_test.rb:185` | `Dalli::DalliError` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activerecord/test/cases/inheritance_test.rb:559` | `Firm::FirmOnTheFly` | FALSE POSITIVE repaired — the same project test executes `Firm.const_set :FirmOnTheFly` at `:555` before this call. |
| `activerecord/test/cases/inheritance_test.rb:560` | `Firm::FirmOnTheFly` | FALSE POSITIVE repaired — the same runtime `Firm.const_set` at `:555` proves the constant. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:385` | `Dalli::DalliError` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activesupport/test/cache/stores/mem_cache_store_test.rb:22` | `Dalli::VERSION` | FALSE POSITIVE repaired — `dalli` 5.0.6 in the lockfile. |
| `activerecord/test/cases/validations_test.rb:136` | `IncorporealModel` | FALSE POSITIVE repaired — the preceding project line `:133` executes `Object.const_set :IncorporealModel`. |

### Mastodon GONE — 13 lines, all FALSE POSITIVE repaired

All 13 are E0104 warnings in the Paperclip processor. They resolve through
the locked dependency surface: `kt-paperclip` 8.0.0, `terrapin` 1.1.1, and
`ruby-vips` 2.3.0 in Mastodon's `Gemfile.lock`; no TRUE POSITIVE was lost.

| file:line | constant | verdict and proof |
|---|---|---|
| `lib/paperclip/vips_lazy_thumbnail.rb:74` | `Terrapin::CommandNotFoundError` | FALSE POSITIVE repaired — `terrapin` 1.1.1 in the lockfile. |
| `lib/paperclip/vips_lazy_thumbnail.rb:38` | `TempfileFactory` | FALSE POSITIVE repaired — `Paperclip::TempfileFactory` is supplied by `kt-paperclip` 8.0.0. |
| `lib/paperclip/vips_lazy_thumbnail.rb:73` | `Paperclip::Error` | FALSE POSITIVE repaired — `kt-paperclip` 8.0.0 defines the Paperclip error surface. |
| `lib/paperclip/vips_lazy_thumbnail.rb:75` | `Paperclip::Errors::CommandNotFoundError` | FALSE POSITIVE repaired — `kt-paperclip` 8.0.0 error namespace. |
| `lib/paperclip/vips_lazy_thumbnail.rb:27` | `Geometry` | FALSE POSITIVE repaired — `Paperclip::Geometry` from `kt-paperclip` 8.0.0, inherited inside `module Paperclip`. |
| `lib/paperclip/vips_lazy_thumbnail.rb:65` | `Terrapin::CommandLine` | FALSE POSITIVE repaired — `terrapin` 1.1.1 in the lockfile. |
| `lib/paperclip/vips_lazy_thumbnail.rb:4` | `Paperclip::Processor` | FALSE POSITIVE repaired — `kt-paperclip` 8.0.0 superclass. |
| `lib/paperclip/lazy_thumbnail.rb:4` | `Paperclip::Thumbnail` | FALSE POSITIVE repaired — `kt-paperclip` 8.0.0 superclass. |
| `lib/paperclip/vips_lazy_thumbnail.rb:72` | `Terrapin::ExitStatusError` | FALSE POSITIVE repaired — `terrapin` 1.1.1 in the lockfile. |
| `lib/paperclip/vips_lazy_thumbnail.rb:26` | `Geometry` | FALSE POSITIVE repaired — `Paperclip::Geometry` from `kt-paperclip` 8.0.0. |
| `lib/paperclip/lazy_thumbnail.rb:17` | `Paperclip::Thumbnail` | FALSE POSITIVE repaired — `kt-paperclip` 8.0.0 superclass. |
| `lib/paperclip/vips_lazy_thumbnail.rb:100` | `Vips::Image` | FALSE POSITIVE repaired — `ruby-vips` 2.3.0 in the lockfile. |
| `lib/paperclip/vips_lazy_thumbnail.rb:94` | `Vips::Image` | FALSE POSITIVE repaired — `ruby-vips` 2.3.0 in the lockfile. |

### Family verdicts and count

| corpus | family | gone | verdict |
|---|---|---:|---|
| rails | Dalli / Dalli::Protocol | 13 | 12 FALSE POSITIVE repaired (constants of the locked `dalli` 5.0.6) + 1 unreachable reference (`Dalli::Protocol::Binary`, version-guarded) |
| rails | project ancestor helpers (`InTimeZone`, `SQLSubscriber`) | 3 | 3 FALSE POSITIVE repaired; definitions read in `activerecord/test/cases/helper.rb` |
| rails | logger severity (`ActiveSupport::Logger::Severity`, `WARN`, `INFO`, `FATAL`, `ERROR`) | 13 | 13 FALSE POSITIVE repaired; included severity module |
| rails | Rack test | 1 | 1 FALSE POSITIVE repaired; locked `rack-test` gem |
| rails | runtime `const_set` (`FirmOnTheFly`, `IncorporealModel`) | 3 | 3 FALSE POSITIVE repaired; writes precede the flagged reads |
| mastodon | Paperclip / kt-paperclip | 7 | 7 FALSE POSITIVE repaired; locked `kt-paperclip` gem |
| mastodon | Terrapin | 4 | 4 FALSE POSITIVE repaired; locked `terrapin` gem |
| mastodon | Vips | 2 | 2 FALSE POSITIVE repaired; locked `ruby-vips` gem |

**TRUE POSITIVES lost: 0.** No silenced line was a reachable NameError: 45
are repaired false positives and 1 is a version-guarded reference that the
lock never evaluates. This regeneration changes warning baselines only, not
the error count.

The regenerated sets come from the gate's own normalized artifacts
(`public-<id>-fresh.txt`), produced by a checked release build at `05a282e`
(crate sources are byte-identical to this branch tip). Each file keeps its
previous line order: the gate compares `sort -u` sets, so the order is
cosmetic, and keeping it makes both diffs pure deletions (rails −33,
mastodon −13). The final gate measurement used the same pinned clone shas
and left Discourse untouched.

**The 85252d8 keyword regression was fixed, not re-pinned.** On this branch,
`85252d8` briefly removed 4 more lines: mastodon `Webpush` at
`app/workers/web/push_notification_worker.rb:53,54` and discourse
`Logster::Web` at `config/routes.rb:51,55`. The new keyword-argument loop in
`check.rs` stopped walking hash elements that are not symbol-keyed: string
keys, constant keys and `**splat` values. Those elements fell into
`infer_expr`'s `_ => Ty::Unknown` arm, which does not visit their children, so
every diagnostic inside them was lost. A scratch fixture showed it: an E0101
error on `take('str' => Widget.nonexistent_class_method)` and E0104 on
`take('k' => Missing)`, `take(Missing => 1)` and `take(**Missing)` all went
silent. Those 4 lines were false positives (the `webpush` and `logster` gems
are in Gemfile.lock), but the change that removed them was a blind spot, not a
correction. The loop now walks a non-symbol pair's key and value and a splat's
value, and all 4 lines are present again in the baselines above.

## First baselines 2026-10-19 — zammad and Homebrew/brew

Two public corpora replace the retired private corpora as sources of
findings. Both were generated from the gate's own normalized artifacts
(`public-<id>.txt` passed through the gate's `sed` + `^{` filter), produced
on m5 by a checked release build at `295e213` (`cargo build --release`,
exit 0). The triage that chose them (a pre-merge branch binary, not this
one) named the families below; every family was re-counted from these
baselines and re-read at its sites in the pinned clones. Counts that differ
from the triage are this binary's.

| id | pinned sha | checked dir | errors | warnings | ita wall (m5) |
|----|-----------|-------------|-------:|---------:|--------------:|
| zammad | `228b456174a989a2f9b5b33de2189a5808499150` | repo root | 275 | 1072 | 0.60–1.02 s |
| brew | `d78c1943dc2b77930691102481df0d9e9bf7e257` | `Library/Homebrew` (`check=`) | 1240 | 156 | 2.45–2.83 s |

### zammad — errors (275 = 271 FALSE POSITIVE + 4 TRUE POSITIVE)

| family | lines | verdict | evidence read |
|---|---:|---|---|
| Z1 project `module Kernel` method called from an instance method (`__`) | 222 | FALSE POSITIVE | `lib/core_ext/kernel.rb:3-8` is `module Kernel; def __(string)`; sites such as `app/models/ai/agent/type/custom_ai_agent.rb:6` call `__('…')` from instance methods. The instance-track lookup does not read project `Kernel`/`Object` reopenings (the class-object track does). |
| Z2 gem class reopened in project code reads as closed | 36 | FALSE POSITIVE | `Net::SMTP` 22: `lib/core_ext/net/smtp.rb:2-47` reopens the locked `net-smtp` 0.5.2 class and calls its private helpers (`check_auth_args`, `tlsconnect`, `do_helo`, …). `Delayed::Worker` 14: `config/initializers/delayed_jobs_log_level.rb:18-19` reopens the locked `delayed_job` 4.1.13 class; sites call its `work_off`, `plugins`, `logger`, `logger=`, `max_run_time=`, `reset`, `run`. Gem name ≠ namespace (`delayed_job` → `Delayed`, bundled `net-smtp` → `Net::SMTP`). |
| Z3 `Class#descendants` (ActiveSupport) | 6 | FALSE POSITIVE | `app/graphql/gql/types/enum/authentication_provider_type.rb:7`, `lib/text/quote_remover/attribution_pattern.rb:27`; ActiveSupport's `core_ext/class/subclasses.rb` defines it and zammad defines no override. |
| Z4 `Kernel.silence_warnings` | 3 | FALSE POSITIVE | `lib/certificate/apply_ssl_certificates.rb:29`, `lib/core_ext/em-websocket/{framing07,masking04}.rb`; ActiveSupport's `core_ext/kernel/reporting.rb` uses `module_function`, so it is also a singleton method of `Kernel`. |
| Z5a abstract class-method stub overridden with arity 1 (E0102) | 2 | FALSE POSITIVE | `lib/tasks/zammad/email_parser/failed_email/base.rb:16,20` call `process_dir(x)`/`process_file(x)` from `def self.process_given_dir_or_file`; the base's `def self.process_dir; end` stubs (l.30-31) take 0 args, and both subclasses (`import.rb`, `delete.rb`) define 1-arg versions — self is always the subclass. |
| Z5b instance delegators installed by `self.inherited` | 2 | FALSE POSITIVE | `lib/import/integration_base.rb:122-123` call `active?`/`display_name` from an instance method; l.13-20 `def self.inherited(subclass)` runs `subclass.delegate %i[identifier active? config display_name] => subclass`, so every subclass instance has them. (The triage called these "subclass hooks"; the mechanism is the `inherited` delegation.) |
| Z6 TRUE POSITIVES | 4 | **TRUE POSITIVE** | see below |

The four TRUE POSITIVES, each read at its site:

1. `lib/enrichment/clearbit/user.rb:166` — `User.of_role(...)` inside
   `class Enrichment::Clearbit::User; class << self; def all`. Lexical lookup
   resolves `User` to `Enrichment::Clearbit::User` itself, which defines no
   `of_role`: `NoMethodError` whenever `.all` runs (it has no in-repo caller).
2. `app/models/channel/email_build.rb:100` — `logger.error e` in the rescue
   of `def self.build` on `module Channel::EmailBuild`; the module has no
   `logger` and zammad defines no global one (l.243 of the same file uses
   `Rails.logger`), so a scrub failure becomes a `NameError` inside the
   rescue.
3. `app/models/store/provider/file.rb:55` — `raise "… #{location} …"` in
   `def self.validate_file(sha)`; `location` is no local and no method there
   (the class method is `get_location(sha)`, l.81), so a SHA mismatch raises
   `NameError` instead of the intended message.
4. `lib/auth/two_factor.rb:55` — `method_object = method_object(method)`;
   no `method_object` method exists anywhere (the sibling is
   `authentication_method_object`, l.79), so the call raises `NoMethodError`.

### zammad — warnings (1072 E0104)

| family | lines | verdict | evidence read |
|---|---:|---|---|
| GraphQL type names (`Boolean`, `ID`) reached through gem ancestry | 247 | FALSE POSITIVE | `field :x, Boolean` in `app/graphql/gql/mutations/*`; the names are `GraphQL::Schema::Member::GraphQLTypeNames` constants of the locked `graphql` 2.6.11, reached by ancestor lookup. |
| stdlib / default-gem constants missing from the inventory (`CGI` 111, `REXML` 21, `SimpleDelegator` 15, `ERB` 9) | 156 | FALSE POSITIVE | e.g. `app/models/channel/filter/attachment_reference_remove.rb:37` `CGI`; `cgi` 0.5.2 is locked and loaded by Rails, `delegate`/`erb` by the framework. |
| project classes defined by a compact path INSIDE a body (`class A::B::C` nested in `module A::B`) | 54 | FALSE POSITIVE | `app/models/store/provider/s3.rb:5` `class Store::Provider::S3::Error` inside `module Store::Provider::S3`; `lib/secure_mailing/pgp/tool/error.rb:23ff` `class SecureMailing::PGP::Tool::Error::NoData` inside `module SecureMailing::PGP::Tool::Error`; `lib/password_policy.rb:7`. Ruby resolves the compact path's first segment lexically to the top-level constant; the reference sites (`users_controller.rb:460` `PasswordPolicy::Error`, …) name a class that exists. Counted mechanically: E0104 whose exact path is written as an indented compact `class`/`module` definition somewhere in the tree. |
| Loofah scrubber constants (`STOP` 12, `CONTINUE` 9) | 21 | FALSE POSITIVE | `lib/html_sanitizer/scrubber/image_size.rb:13`; `Loofah::Scrubber::STOP`/`CONTINUE`, reached through the scrubber superclass of the locked `loofah` gem. |
| gem constants with no declaration (`WhatsappSdk`, `Capybara`, `Faker`, `VCR`, `ZendeskAPI`, `Selenium`, `RuboCop`, `ActiveRecord::SessionStore`, …) | 594 | FALSE POSITIVE (class verdict) | the external-declaration gap: sampled roots are locked gems (18 of the largest roots matched `Gemfile.lock` by name; `ActiveRecord::SessionStore::Session` at `app/channels/application_cable/connection.rb:31` is `activerecord-session_store`). Not read site by site; a site in this family that names no gem constant is unaudited until read. |

### brew — errors (1240, all FALSE POSITIVE)

The mechanical oracle agrees: `sorbet tc` (static binary 0.6.13437, run
from `Library/Homebrew`, 0.41 s, re-run 2026-10-19 at the pin) reports 11
errors, all environmental — 5× 5035 in `standalone/sorbet.rb` (local Sorbet
older than brew's pinned 0.6.13544), 1× 7004 `Coverage.start(eval:)`, and
3× 5002 + 1× 7003 + 1× 1004 from a `require_relative` into `.github/`
outside the checked dir (itaruby warns on the same constant, below). None
lands on any itaruby error line.

| family | lines | verdict | evidence read |
|---|---:|---|---|
| B1 `sig` undefined on class/module bodies | 1196 | FALSE POSITIVE | `extend/module.rb:1-2` is `class Module; include T::Sig`, which puts `sig` on every class and module object; sites such as `api/cask_download.rb:11` call `sig {` in a module body. A mixin into a project reopening of `Module` is not read on the class-object surface. |
| B2 `Kernel#Pathname` from a class method | 18 | FALSE POSITIVE | `api/packages_index.rb:32` `Pathname("…")` inside `def self.path_for`; `global.rb:159` requires `extend/pathname`, which loads stdlib `pathname`, whose private `Kernel#Pathname` is reachable with self = a class. |
| B5 class reopened through a conditional constant alias (vendored concurrent-ruby) | 18 | FALSE POSITIVE | `vendor/…/concurrent/atomic/lock_local_var.rb:19-28` sets `LockLocalVar = ThreadLocalVar` or `= FiberLocalVar`, then `class LockLocalVar; end` (a doc stub) reopens the ALIASED class; `value`/`value=` (`reentrant_read_write_lock.rb:163ff`) are defined on both targets. Not in the triage (its binary did not emit it). |
| B3 Enumerable methods on an includer when the project reopens `module Enumerable` | 7 | FALSE POSITIVE | `options/options.rb:6` `include Enumerable` with `def each` (l.35); `extend/enumerable.rb:4` reopens `module Enumerable`; `to_a` ×5 (`options.rb:75,106`, `formula_installer.rb:884`, `tab/tab.rb:500`), `map` (l.89), `any?` (l.94). The reopening fragment shadows the core module's surface. |
| B4 project `class Object` method on an instance receiver | 1 | FALSE POSITIVE | `dev-cmd/bump-cask-pr.rb:162` `new_version.present?`; `extend/blank.rb:4,28` is `class Object … def present?`. Same root as zammad Z1. |

### brew — warnings (156 E0104: 113 project, 43 vendor)

| family | lines | verdict | evidence read |
|---|---:|---|---|
| W1 RSpec `stub_const("Name", …)` | 77 | FALSE POSITIVE | `test/cli/parser_spec.rb:7` `stub_const("Cmd", Class.new(…))` (58 `Cmd`); `SubcommandTestCmd` 7, `TestCat` 6, `TestSubcommand` 2, `TapiocaArgsTestCmd` 2, `Tac` 1 (`test/abstract_command_spec.rb:56`), `TestChecker` 1 (`test/cmd/bundle/check_subcommand_spec.rb:424`). |
| W2 REXML | 15 | FALSE POSITIVE | `bundle_version.rb:31`, `livecheck/strategy/xml.rb`; `require "rexml/document"` (bundled gem missing from the inventory). |
| W3 RBI constant alias / nesting inside RBI namespaces | 12 | FALSE POSITIVE | `rubocops/shared/helper_functions.rb:17` `RuboCop::ProcessedSource` (aliased to `RuboCop::AST::ProcessedSource` in `sorbet/rbi/gems/rubocop@*.rbi`), `rubocops/ternary_to_if.rb:26` `VariableForce`, `NodePattern::Macros`. |
| W4 misc project | 8 | FALSE POSITIVE | `startup/bootsnap.rb:86` and `test/startup/bootsnap_spec.rb:58` optional `Bootsnap`; `extend/ENV/sensitive.rb:10` `Sorbet::Private::Static::ENVClass`; `test/shims/super/cc_spec.rb:13` `CcShim::Cmd` defined via a string. |
| W4b class defined outside the checked dir | 1 | FALSE POSITIVE (scope) | `test/stale_lead_maintainer_pr_approval_spec.rb:7`; the class lives in `.github/scripts/approve_stale_lead_maintainer_prs.rb:12`, reached by `require_relative "../../../.github/…"` outside `Library/Homebrew`. Sorbet reports the same constant (5002). |
| V1 vendored gems: platform-guarded constants (`::XZ`, `::Brotli`, `::LZ4`, `::Zstd`, `LZFSE`, JRuby/Truffle/C-ext classes) | 31 | FALSE POSITIVE | `vendor/…/bindata-3.0.1/lib/bindata/transform/lzma.rb:17` optional codec gems; `concurrent/array.rb:35-43` engine-guarded `JRubyArray`/`TruffleRubyArray`. |
| V2 vendored concurrent-ruby: constants through ancestry / conditional superclass alias | 12 | FALSE POSITIVE | `executor/cached_thread_pool.rb:40` `DEFAULT_THREAD_IDLETIMEOUT`, defined on `RubyThreadPoolExecutor`, the superclass reached through `ThreadPoolExecutorImplementation = case …` (`thread_pool_executor.rb:10`); `executor/abstract_executor_service.rb:97` `DEBUG`, written by a multiple assignment in `concern/logging.rb:11` and included through `ExecutorService` (`executor_service.rb:158`). |

**Vendored gems stay in the baseline.** `Library/Homebrew/vendor/bundle`
is committed and walked, and it stays walked: the vendored
`sorbet-runtime` 0.6.13544 is what defines most of `T::*`, so excluding it
(the triage measured it with a `.ignore`) adds 65 `T::Class`/`T::Range`/…
E0104 to project code and moves 6 `sig` rows — a different corpus, not a
filtered one. Its 61 rows (18 E0101 + 43 E0104) stay in the set as well:
the gate has one normalization and no row filter, and a second one would
be a second convention; and vendored gem code is real Ruby that this
checker reads, where B5 is a false-positive family the project rows alone
would never have shown.

**TRUE POSITIVES: zammad 4, brew 0.** Every other error line on both
corpora is a false positive with a named mechanism, so each family above is
a fix with a known size; a fix re-baselines downward and its GONE lines are
ledgered against these families.

## Regeneration 2026-10-19 — brew B1: mixins of a core reopening reach class objects

The fix: the class-object track's core consult
(`core_object_instance_surface`, the `Class`/`Module`/`Object`/`Kernel`/
`BasicObject` chain) now also reads the MIXINS a project reopening of
those names wrote, in MRO order (prepends, own defs, includes). It reads
literal definitions only and answers `Found` or nothing. An unresolved or
open mixin is skipped, as it was before mixins were read at all, so the
only verdict that moves is `NotFound` -> `Found`, and only for a name that
some such mixin literally defines. Brew's `class Module; include T::Sig`
(`extend/module.rb:1-2`) resolves because `T::Sig#sig` is literal in the
vendored sorbet-runtime (`vendor/bundle/ruby/4.0.0/gems/sorbet-runtime-0.6.13544/lib/types/sig.rb:98`),
even though `T::Sig` is declared open by `declarations/gems.rbi`.

A fail-closed variant was measured first and rejected. It made an open or
unresolved mixin answer `Inconclusive`, and on rails it took the class-object
track down wholesale: rails' own `class Object; include
ActiveSupport::Tryable` (`activesupport/lib/active_support/core_ext/object/try.rb:33`)
names a module the index holds open, so every class-object lookup went
Inconclusive. It silenced the reachable NoMethodError at
`activesupport/test/autoloading_fixtures/raises_no_method_error.rb` (the
fixture's whole point; constantize tests expect that raise). Brew also lost
its 18 B2 lines, for that blanket reason rather than B2's own mechanism.
The shipped variant leaves both in place.

Measured with the gate's own normalization against the pinned clones:

| corpus | new | gone |
|---|---:|---:|
| rails | 0 | 0 |
| mastodon | 0 | 0 |
| discourse | 0 | 0 |
| zammad | 0 | 0 |
| brew | 0 | 1196 |

### Brew GONE: 1196 lines, all family B1, all FALSE POSITIVE

| family | gone | verdict |
|---|---:|---|
| B1 `sig` undefined on class/module bodies | 1196 | FALSE POSITIVE repaired. Every line is E0101 ``undefined method `sig` `` in 197 files, none under `vendor/` and 4 under `test/`. Sites read: `api/cask_download.rb:11` (module body), `keg_only_reason.rb:7` (class body), `bundle/dumper.rb:12` (`module Homebrew::Bundle::Dumper`), `test_runner_formula.rb:7`, `api/packages_index.rb:269` and `build_environment.rb:17`; none of these files extends `T::Sig` itself, and all of them reach `sig` through `class Module; include T::Sig`. |

**TRUE POSITIVES lost: 0.** brew's error set goes 1240 -> 44 (B2 18, B5 18,
B3 7, B4 1, all unchanged); warnings are unchanged. `brew.jsonl` keeps its
previous line order, so the diff is a pure deletion of 1196 lines, and its
`sort -u` set equals the gate's fresh artifact byte-for-byte.

## Regeneration 2026-10-20 — brew H4/H4b: `sorbet/config --ignore` honored the way Sorbet matches it

The change: `--ignore` entries now match the way sorbet 0.6.13437 was
observed to match them (a `/`-leading entry is an anchored prefix of
`/<path relative to the input dir>`, any other entry matches anywhere, whole
names only), and an ignored `.rb` is read as SUPPRESSION-ONLY evidence
(`IgnoredFiles`) and never checked or reported. Brew's
`Library/Homebrew/sorbet/config` lists `--ignore=/vendor/bundle`,
`/vendor/gems`, `/vendor/ruby`, `/vendor/portable-ruby`, `/test/.gem`,
`/spec/stub`, `Formula` and `Casks`. Before this change the matcher compared
`Path::components()`, so `/vendor/bundle` began with a root component that
no relative path has, and every `/`-leading entry was dead: brew's vendored
gems were checked and reported. Now 397 `.rb` under `vendor/bundle`, 2
under `vendor/gems` and 203 under test-fixture `Casks/`/`Formula/` dirs
are ignored (the other entries match no file at the pin).

Measured with the gate's own normalization (`PUBLIC_COLUMN=ci`) against the
pinned clones, release build of the branch merged with main at
`cb9b0be` (B1 included):

| corpus | new | gone |
|---|---:|---:|
| rails | 0 | 0 |
| mastodon | 0 | 0 |
| discourse | 0 | 0 |
| zammad | 0 | 0 |
| brew | 0 | 61 |

(Measured against main before B1 the brew drift was 0 new / 67 gone: the
extra 6 were `sig` E0101 on a module that `extend T::Helpers`, which B1's
regeneration above already removed.)

### Brew GONE: 61 lines, every one inside the ignored `/vendor/bundle`

One mechanism covers all 61: the line's file is under
`brew/Library/Homebrew/vendor/bundle/`, which brew's own `sorbet/config`
ignores, and nothing inside an ignored path is reported. Checked
mechanically: 61 of 61 gone paths start with that prefix, 0 gone lines lie
outside it, and the fresh set holds 0 `vendor/` rows (the old baseline
held exactly 61, the vendored rows counted in "Vendored gems stay in the
baseline" above). No gone line comes from the two other H4 mechanisms
(a constant defined only in an ignored file, `OpenReason::IgnoredReopening`):
those could only move project rows, and none moved.

| family (first-baseline ledger) | gone | verdict |
|---|---:|---|
| B5 class reopened through a conditional constant alias (`value`/`value=` for `Concurrent::LockLocalVar`, `concurrent/atomic/reentrant_read_write_lock.rb:163-337`) | 18 E0101 | FALSE POSITIVE, now out of scope. Re-read `concurrent/atomic/lock_local_var.rb:19-28`: `LockLocalVar = ThreadLocalVar` / `= FiberLocalVar`, then `class LockLocalVar; end`. |
| V1 platform-guarded constants (`::Zstd`/`::Brotli`/`::LZ4`/`::XZ` in `bindata-3.0.1/lib/bindata/transform/*.rb:17,31`; `LZFSE` in `ruby-macho-7.0.0/lib/macho/macho_file.rb:542,546`; `JRuby*`/`TruffleRuby*`/`Java*`/`C*` in concurrent-ruby) | 31 E0104 | FALSE POSITIVE, now out of scope. Re-read `concurrent/atomic/atomic_fixnum.rb:99-105` (`case when on_cruby? && c_extensions_loaded? then CAtomicFixnum when on_jruby? then JavaAtomicFixnum`) and `bindata/transform/zstd.rb:17` (optional codec gem). |
| V2 constants through ancestry / conditional superclass alias (`DEFAULT_THREAD_IDLETIMEOUT` ×3, `DEFAULT_MAX_QUEUE_SIZE` ×2, `DEFAULT_MAX_POOL_SIZE`, `FALLBACK_POLICY_CLASSES`, `DEBUG` ×3, `ERROR`, `WARN`) | 12 E0104 | FALSE POSITIVE, now out of scope. Re-read `concurrent/executor/cached_thread_pool.rb:40-43`; the constants are defined on `RubyThreadPoolExecutor`, reached through `ThreadPoolExecutorImplementation = case …`. |

**These families are NOT repaired in the checker.** B5's alias reopening
and V2's conditional-superclass lookup are still gaps; they leave the
baseline because brew declares its vendored gems out of scope, exactly as
`srb tc` treats them (its 11 errors at the pin include none in `vendor/`).
A project that does not ignore its vendored code still sees them.

**Vendored gems are still read.** The paragraph "Vendored gems stay in the
baseline" above is superseded for reporting only: `vendor/bundle` is still
walked and still defines `T::*` (now as suppression-only evidence), so the
65 `T::Class`/`T::Range`/… E0104 that the triage's `.ignore` exclusion
produced in project code do NOT appear — the run adds 0 lines.

**TRUE POSITIVES lost: 0.** All 61 were FALSE POSITIVE in the first-baseline
audit. brew's error set goes 44 -> 26 (B2 18, B3 7, B4 1, unchanged);
warnings 156 -> 113 (the 113 project rows, unchanged). `brew.jsonl` keeps
its previous line order, so the diff is a pure deletion of 61 lines, and its
`sort -u` set equals the gate's fresh artifact byte-for-byte.

## Regeneration 2026-10-20 — task/sig-rbi (Sorbet sig contracts) merged with main at `cb12bbe`

Measured with the gate's own normalization (`PUBLIC_COLUMN=ci`) against the
pinned clones, release build of the branch merged with main at `cb12bbe`
(H4/H4b and H5 included):

| corpus | new | gone |
|---|---:|---:|
| rails | 0 | 0 |
| mastodon | 0 | 0 |
| discourse | 0 | 0 |
| zammad | 0 | 0 |
| brew | 0 | 2 |

Before this branch's last fix the brew drift was 0 new / 5 gone. Three of
the five were `Pathname` E0101 on `module Utils`
(`utils/git_repository.rb:16,28,39`, family B2). They went silent because
one `sig { type_parameters(:Item, :Result).params(...).returns(...) }` in
`utils.rb:83-89` opened `Utils`: this branch opened a class for every sig
its contract grammar refused, where `main` reads any sig whose outermost call
is `returns(X)`/`void` as type metadata (bead ita-4xy). That was a blind
spot, not a correction, and it is fixed in source: such a sig is still no
contract, but its class stays closed
(`uncontracted_sig_of_a_recognized_shape_keeps_the_class_closed`, mutant
"uncontracted sig shape opens its class"). The 3 lines are back.

### Brew GONE: 2 lines, family B3, FALSE POSITIVE

| line | verdict |
|---|---|
| `tab/tab.rb:500` `used_options.to_a` | FALSE POSITIVE (B3). `Tab#used_options` (`tab/tab.rb:335-338`) is `sig { returns(Options) }` over `Options.create(@used_options)`, and `Options` (`options/options.rb:6`) does `include Enumerable` with `def each`, so `to_a` exists. |
| `formula_installer.rb:884` `effective_build_options_for(formula).used_options.to_a` | FALSE POSITIVE (B3), same receiver: `BuildOptions#used_options` (`build_options.rb:110-113`) is `sig { returns(Options) }`. |

Mechanism: on `main` the receiver is typed `Options` only by the declared
`returns(Options)`, which `main` uses when body inference answers nothing.
This branch lets a sig type a consumer only where sorbet-runtime is proven to
enforce it (AGENTS.md, "A project's Sorbet `sig { ... }` is a contract, not a
hint"). In the full brew tree it is not proven, so the receiver is `Unknown`.
`standalone/sorbet.rb:109-123` (a no-op `T::Sig#sig`, plus no-op validation
handlers for non-test runs) is one hazard. It is not the only one: blanking
those lines in a copy of the tree still leaves both lines silent, and the
remaining trigger has not been pinned down. Either way, the B3 lookup gap
(a project `module Enumerable` reopening that shadows the core module)
is no longer reached from these two sites. It is still reached
from inside `Options` itself (`options/options.rb:75,89,94,106`, unchanged).
A three-file reduction confirms that the declared type is the only source:
`tab/tab.rb` + `options/options.rb` + `extend/enumerable.rb` loses
`tab.rb:500` under this branch. It returns once a `Gemfile.lock` locks
`sorbet-runtime` and `class Module; include T::Sig` is present, which is
when a sig counts as enforced.

**TRUE POSITIVES lost: 0.** Both lines were FALSE POSITIVE in the
first-baseline audit (B3). brew's error set goes 26 -> 24 (B2 18, B3 5, B4
1); warnings are unchanged. `brew.jsonl` keeps its previous line order, so
the diff is a pure deletion of 2 lines, and its `sort -u` set equals the
gate's fresh artifact byte-for-byte.

## Regeneration 2026-12-11 — zammad Z1 / brew B4: project `Kernel`/`Object` reopenings on the instance track (issue #6, FP-O)

The change: after a complete ancestor chain, the instance-track lookup
(`lookup_method`) now asks the project's reopenings of `Object`, `Kernel`
and `BasicObject` about the name (`core_chain_definition`, the same consult
the class-object track already used). It is Found-only and keyed on a literal
definition of the name, because those links are shared by every receiver. An
unreadable reopening or mixin is skipped, never answered `Inconclusive`.

Measured on m5 with the gate's own normalization (`PUBLIC_COLUMN=dev`) against
the pinned clones, release build of `bffdf46` (`cargo build --release`,
exit 0):

| corpus | new | gone |
|---|---:|---:|
| rails | 0 | 0 |
| mastodon | 0 | 0 |
| discourse | 0 | 0 |
| zammad | 0 | 222 |
| brew | 0 | 1 |

### zammad GONE: 222 lines, family Z1, all FALSE POSITIVE

Every gone line is E0101 ``undefined method `__` `` in 61 files. A
mechanical check against the pinned clone found a `__` call at the blamed
column on all 222 lines and on no other line. The method's only definition
is `lib/core_ext/kernel.rb:3-8` (`module Kernel; def __(string) string;
end`), which `config/initializers/core_ext.rb` loads. No class under
`app/` or `lib/` subclasses `BasicObject`. Sites read:
`app/policies/ticket/shared_draft_start_policy.rb:26` (a private instance
method) and `app/models/setting/validation/saml/security.rb:16`.

### brew GONE: 1 line, family B4, FALSE POSITIVE

`dev-cmd/bump-cask-pr.rb:162` `new_version.present?` on
`Homebrew::BumpVersionParser`. `extend/blank.rb:4,28` is `class Object …
def present? = !blank?`, which `global.rb:151` requires. This is the
"same root as zammad Z1" the first-baseline ledger named.

**TRUE POSITIVES lost: 0.** zammad's error set goes 275 -> 53 (Z2 36, Z3 6,
Z4 3, Z5a 2, Z5b 2, Z6 4 TRUE POSITIVE, all unchanged). brew's goes
24 -> 23 (B2 18, B3 5). Warnings are unchanged on both. Both `.jsonl` files
keep their previous line order, so each diff is a pure deletion, and each
`sort -u` set equals the gate's fresh artifact byte for byte.

## Regeneration 2026-12-23 — zammad Z2: gem classes reopened under a namespace the gem name does not spell (issue #6)

Two causes, both needed for `Delayed::Worker`: no table entry paired
`delayed_job` with `Delayed`, and zammad locks its fork of the gem in a
`GIT` section, which the lock reader skipped (first-baseline ledger named
only the first). `net-smtp` now maps to the exact path `Net::SMTP`.

Measured on m1 (`PUBLIC_COLUMN=m1`, `cargo build --release` exit 0):
rails, mastodon and discourse 0 new / 0 gone; zammad 0 new / 36 gone. The
other gems the corpora lock from `GIT` (mastodon `webpush`, zammad
`autodiscover` and `delayed_job_active_record`) move no line.

### zammad GONE: 36 lines, all FALSE POSITIVE, every line read

| receiver | lines | sites | evidence |
|---|---:|---|---|
| `Net::SMTP` | 22 | `lib/core_ext/net/smtp.rb:7,12-17,20,21,23,32,34,36,38,47` | all 17 distinct names called there are methods of `net-smtp` 0.5.2, the locked version, asked of MRI with `method_defined?`/`private_method_defined?` |
| `Delayed::Worker` | 14 | `config/initializers/delayed_jobs_{settings_reset,user_info_reset}.rb:22`, `delayed_jobs_timeout_per_job.rb:13`, `db/migrate/20180410000001_cleanup_user_preferences_notification_sound2.rb:58`, `lib/background_services/service/base_delayed_jobs.rb:29,47`, `spec/jobs/application_job_spec.rb:28,118,122,128,134,143,167,178` | `lib/delayed/worker.rb` at the locked revision `0f1644cc`: `cattr_accessor` for `max_run_time` (:31), `logger` and `plugins` (:34); `def self.reset` (:43), `def work_off` (:219), `def run` (:238) |

**TRUE POSITIVES lost: 0.** zammad's error set goes 53 -> 17 (Z3 6, Z4 3,
Z5a 2, Z5b 2, Z6 4 TRUE POSITIVE, all unchanged); warnings are unchanged.
The diff is a pure deletion and the sorted set equals the gate's fresh
artifact.

## Regeneration 2026-12-23 — brew B2: `Kernel#Pathname` on the class-object track (issue #6, FP-I)

The instance track already knew `Pathname`; the class-object track reads
the bare-call tail, which had `URI` and `pp` but not `Pathname`. Same
measurement as above: brew 0 new / 18 gone, the other four corpora
unmoved by it.

### brew GONE: 18 lines, family B2, all FALSE POSITIVE, every line read

Each is a receiverless `Pathname(...)` inside a class method:
`api/packages_index.rb:32,112`, `cask/token_generator.rb:75` (twice) and
`:112`, `os/linux/ld.rb:50,104`, `os/mac/xcode.rb:106`,
`utils/bottles.rb:77,133`, `utils/git.rb:113,120,142`,
`utils/git_repository.rb:16,28,39`, `utils/github/actions.rb:46,47`.
`standalone/init.rb:56` loads stdlib `pathname`
(`FastBootRequire.from_rubylibdir("pathname")`), and brew pins Ruby 4.0.7
(`.ruby-version`); on 4.0.5 MRI answers `Kernel#Pathname` with no `require`
at all, on 3.4.2 only after one. The first-baseline ledger credited
`global.rb:159`, which loads brew's own `extend/pathname`, not the stdlib.

**TRUE POSITIVES lost: 0.** brew's error set goes 23 -> 5 (B3 5); warnings
are unchanged. Pure deletion, same check as above.

## Regeneration 2026-12-27 — brew W1-W4: constants that exist only at runtime (issue #6)

Five suppression-only channels, each with a misspelled control beside it
(`crates/itaruby/tests/const_evidence.rs`): `stub_const`, bundled REXML,
RBI value writes, `.rbi` files outside `sorbet/rbi`, and
`X.module_eval(<non-literal>)`.

Measured on m1 (`PUBLIC_COLUMN=m1`, `cargo build --release` exit 0):

| corpus | new | gone |
|---|---:|---:|
| rails | 0 | 0 |
| mastodon | 0 | 13 |
| discourse | 0 | 1 |
| zammad | 0 | 25 |
| brew | 0 | 112 |

### GONE: 151 lines, all E0104, all FALSE POSITIVE

| family | brew | zammad | mastodon | discourse | evidence |
|---|---:|---:|---:|---:|---|
| W1 `stub_const` | 77 | 25 | 13 | 0 | checked by script: each line's file stubs that exact literal, in a hook or example whose block encloses the reference |
| W2 REXML | 15 | 0 | 0 | 1 | `require "rexml/document"` defines all four names (`Document`, `Element`, `XMLDecl`, `UndefinedNamespaceException`) in rexml 3.4.4; discourse requires it at `lib/feed_element_installer.rb:3` |
| W3 RBI | 12 | 0 | 0 | 0 | `sorbet/rbi/gems/rubocop@1.91.0.rbi`: `RuboCop::NodePattern =` (:4256), `RuboCop::ProcessedSource =` (:4348), `RuboCop::TargetRuby::DEFAULT_VERSION =` (:4562), `RuboCop::Cop::VariableForce::*` (:3973-4019); `rubocops.rbi:4,9` declares `VariableForce::Variable` and `VariableTable` |
| W4 `Bootsnap` | 4 | 0 | 0 | 0 | `startup/bootsnap.rbi:34` |
| W4 `Sorbet::Private::Static::ENVClass` | 2 | 0 | 0 | 0 | `extend/ENV.rbi:11-21` |
| W4 `CcShim::Cmd` | 2 | 0 | 0 | 0 | `test/shims/super/cc_spec.rb:12` evaluates the source of `shims/super/cc` in `CcShim` |

W4b (1 line, `test/stale_lead_maintainer_pr_approval_spec.rb:7`) stays: the
class lives outside the checked directory and Sorbet reports it too.

**TRUE POSITIVES lost: 0.** Error sets are unchanged on all five. brew goes
118 -> 6 (5 errors, 1 warning). The planted defects of PR #40, replayed on
brew with the binaries before and after, give the same hits per family;
renamed constants stay at 27 of 29. Pure deletion: the baselines keep their
line order and each sorted set equals the gate's fresh artifact.

## Regeneration 2026-12-27 — bodies behind `private def x`, and six gem constants

The checker now visits the body of a `def` passed to a class-body call and
the parts of `recv[args] ||= value`. On the pinned clones the new code
brought six E0104 warnings, every one read and FALSE POSITIVE:
`Builder::XmlMarkup` (rails, 3), `::Mysql2::Client::FOUND_ROWS` (rails, 1),
`DidYouMean::SpellChecker` (discourse, 1) and
`DiscourseAi::Tokenizer::OpenAiCl100kTokenizer` (discourse, 1). No E0101.

They were fixed at the cause, `declarations/gems.rbi`, by exact name, each
read in the gem's source (versions in that file). That also ends the
warnings the same names already gave: 18 lines gone, none new.

| corpus | gone | lines |
|---|---:|---|
| rails | 5 | `DidYouMean::SpellChecker` at `guides/rails_guides/generator.rb:257` and `railties/lib/rails/test_unit/runner.rb:74`; `OPTION_MULTI_STATEMENTS_ON`/`_OFF` at `mysql2/database_statements.rb:37,114`; `Builder::XmlMarkup` at `activesupport/test/xml_mini_test.rb:70` |
| discourse | 5 | `OpenAiCl100kTokenizer` in `plugins/discourse-ai`: `spawn_agent.rb:81`, `ai_agents_controller.rb:37`, `ai_mcp_server.rb:115`, `ai_tool_serializer.rb:23`, `embedding_definition.rb:26` |
| zammad | 8 | `Builder::XmlMarkup` at `placetel_controller.rb:66,87,96,105` and `sipgate_controller.rb:70,96,105,114` |

mastodon and brew are unmoved. **TRUE POSITIVES lost: 0**; no error line
moved. Each `sort -u` set equals the fresh output of the release binary,
line by line.

## Regeneration 2026-12-28 — two new JSON fields

`--format=json` now writes `suggestion` and `defined_at` when it knows them.
No line came or went: with the two fields removed, each file is the one it
replaces, line by line. A `suggestion` is the closest name by spelling. It is
not audited here, and it is not a claim that the name is the right one.

## Regeneration 2026-12-28 — a reopened Ruby module keeps its own methods

`module X` naming a core or stdlib module other than `Singleton` now counts
as a reopening, as `class X` already did. 8 E0101 lines gone, none new,
every one read and FALSE POSITIVE:

| corpus | gone | lines |
|---|---:|---|
| brew | 5 | `to_a`, `map` and `any?` on `Options` at `options/options.rb:75` (twice), `89`, `94`, `106`: the class includes `Enumerable` and defines `each`; brew reopens `Enumerable` in `extend/enumerable.rb` |
| zammad | 3 | family Z4, `Kernel.silence_warnings`: ActiveSupport's `module_function`; zammad reopens `Kernel` in `lib/core_ext/kernel.rb` |

rails, mastodon and discourse are unmoved. **TRUE POSITIVES lost on clean
code: 0.** The cost shows on planted defects: a misspelled method on a class
that includes a module the project reopens is now silent.
