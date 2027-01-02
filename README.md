
![itaruby — Ruby type checker, inference-first, zero annotations: write normal Ruby, run `ita check`, get a proven diagnostic](docs/assets/itaruby-how-it-works.webp)

# itaruby

*itá* means "stone" in Tupi — itaruby looks at the stone and says whether it
is a real ruby. It is a Ruby type checker written in Rust, inference-first
(in the style of [ty] and [Pyrefly], not Sorbet): no annotations required,
and fast enough to stream diagnostics as you type.

[ty]: https://github.com/astral-sh/ty
[Pyrefly]: https://github.com/facebook/pyrefly

Findings, benchmark and status: <https://aryrabelo.com/en/itaruby/>.

## What it is

ruby-lsp has no type system of its own — its diagnostics are syntax (via
prism) plus lint rules, and its `TypeInferrer` resolves literals/`self`/
constants and otherwise guesses from a capitalized variable name. Its own
roadmap names the gap it doesn't fill yet: "Allow the Ruby LSP to connect to
a typechecker add-on to improve accuracy," with no tracking issue and no
implementation. ruby-lsp already has a deference mechanism for this
(`GlobalState#detect_typechecker`); it just only recognizes `sorbet-static`
today.

itaruby is built to be that add-on: inference-first, zero annotations
required, real-time. It ships as:

- `ita check <path>...` — batch CLI, human-readable output plus
  machine-readable `--format=json` and `--format=agent` modes. It reports on
  the given paths and reads the whole project around them. With
  `--trust-sigs` it also checks Sorbet `sig`s, `T.let` and props that the
  runtime is not proven to enforce.
- `ita server` — a real-time LSP server (push and pull diagnostics,
  `textDocument/hover`, `textDocument/definition`). It follows `.rb`, `.rbi`
  and `Gemfile.lock` files that change outside the editor, when the editor
  supports dynamic registration for file events (the ruby-lsp add-on does
  not yet).
- `ita definition <path>:<line>:<col>` / `ita hover <path>:<line>:<col>` —
  the scriptable, one-shot CLI twins of the LSP requests.
- `scripts/ruby-lsp-itaruby` — a ruby-lsp addon gem that plugs `ita server`
  into a running ruby-lsp session as a diagnostics source.
- `scripts/vscode` — a reference VS Code extension for editors that don't
  run ruby-lsp.

## Status

Alpha, pre-1.0. The core contract already holds — see "Invariant #1" below —
but the checker doesn't yet handle autoload, refinements, or block
parameter types, and the launch bar (below) hasn't been cleared yet.

The class-object track armed on 2026-09-21: a call on a project class
object (`Page.find_by_slog`) is now checked the same way a call on an
instance is, gated on the receiver's whole singleton ancestry being
closed. It shipped as a measurement — the dark-singleton census bucketed
every would-be accusation on the three public corpora until the residue
was 8 records across rails/mastodon/discourse, each read and proven to
raise under MRI.

This alpha is not a replacement for Sorbet in annotated projects. A
project method's own recognized `sig { ... }` is checked as a contract.
Its declared return types the caller only where body inference answers
nothing (an inferred return always wins: sorbet-runtime proves only
`is_a?`, which a decorator overriding it also passes), a collection by its
category only (`returns(T::Array[String])` is `Array[untyped]` to the
caller): sorbet-runtime never checks type arguments. A declared param
never types the method body. `X.new` types nothing when a project
singleton `new` may answer it (on `X`, a superclass or an extended or
singleton-prepended module, `def X.new` anywhere, or an extended module
whose methods are not fully known). The contract accuses only values
WRITTEN as literals (strings, symbols, numbers, `nil`, `true`/`false`,
Array/Hash literals, ranges, regexps, `__FILE__`/`__LINE__`): a literal
the body returns contradicts the declared return (E0109) only when every
return point (each reachable explicit `return` and each leaf of the
reachable implicit tail) is a literal and none fits; a literal argument
that contradicts a declared param, matched by name, is E0103. A variable, `self`, a constant or any call is never judged, so a
contradiction carried by an inferred value is a known false negative. A
sig accuses and types callers only where sorbet-runtime provably enforces
it; otherwise it is inert (no E0103/E0109, no declared type for callers). Inert everywhere in a project
whose visible `Gemfile.lock` names `sorbet-runtime-stub` or never names
`sorbet-runtime` (no lock found: judged from source), or where any Ruby
file under the project root (the nearest directory holding a `Gemfile`,
`Gemfile.lock` or `.git`, so `ita check app/` still reads
`config/initializers`, a `Rakefile`, `*.rake`, `*.gemspec`, `config.ru`
and `bin/*`) references `T::Configuration` or `T::Private` in any
spelling other than the literal statement
`T::Configuration.default_checked_level = :always`, defines a method
named `sig` on any receiver, or defines a `method_added`/
`singleton_method_added` that never calls `super` (a `define_method` or
`alias` spelling of either counts as one); a file outside the checked
paths that defines `is_a?`/`kind_of?`/`instance_of?` does too. Inert per
sig for `.checked(:never)`/`.checked(:tests)`, and per class when
`T::Sig` is not extended by the class or a superclass (or included into
every class via `Object`/`Module`/`Class`). An RBI is never
checked at runtime, so it is never a contract: no RBI accuses, and no RBI
types the callers of a method the project source defines. A method that
exists only in an RBI (a gem, a Tapioca DSL file) still types its callers
with its declared return, type arguments erased, and its params are never
judged. Everything else stays silent rather than guessed:
generics, procs, overloads, rest and block parameters, duplicate
definitions or any other redefinition (a `class << X` patch, a hook, a
`class_eval`, a reopen through a constant alias), and open classes. A
method defined through a receiver no constant names (`k.class_eval { def
m }`, `k.define_method(:m)`, `def k.m`, `k.prepend(M)`, a block parameter
of `[A, B].each`) takes the contract of every method of that name off,
everywhere; one whose name cannot be read (`define_method(name)`, a
string body, a bare `eval`) takes every contract off. A literal of a core
class whose `is_a?`, `kind_of?` or `instance_of?` the project redefines
never accuses. Two known
gaps follow from that: `Foo.new(...)` is not checked against
`initialize`'s `sig`, and a method with a `*rest`, `**kwrest`, `&block` or
post parameter loses its whole contract, the return type included. Keep running
`srb tc` alongside itaruby to preserve your existing Sorbet checks.

## Quick start

```sh
git clone https://github.com/aryrabelo/itaruby.git
cd itaruby
cargo build --release
./target/release/ita check app/          # batch; exit 1 if there's an Error
./target/release/ita check app/models/invoice.rb  # one file, against its project
./target/release/ita server              # LSP over stdio
```

### What is read, what is reported

The path you give is what gets reported. What gets read is the project
around it: the nearest directory, going up, with a `Gemfile`, a
`Gemfile.lock` or a `.git`. `ita definition` and `ita hover` read the same
project. The home directory is never taken for a project from below.

With no project around the path, or when git ignores it, only the files under
it are read (for `definition` and `hover`, the files beside it). When there
are Ruby files there, stderr says so, and their unknown constants come
without a suggested name.

Paths given together are read together, even from different projects: a name
one of them defines counts as defined for all. Run `ita check` once per
project to keep them apart.

To keep a tree of fixtures out of the project, name it in a `.itaignore`
file (`.gitignore` syntax), or put a `.itaignore` holding `*` inside it.
Checked by its own path, that tree is read alone.

### Output for programs

`--format=json` prints one object per diagnostic: `path`, `line`, `column`,
`code`, `severity`, `message`. When a close name exists it adds `suggestion`,
and when itaruby knows where that name is defined, `defined_at` with `path`,
`line` and `column`.

`--format=agent` prints one line per diagnostic, then a markdown block for
each contradiction (E0107) and each type it could infer, then a summary. The
exit code is 1 exactly when the summary counts an error.

```
app/services/billing.rb:4:12 E0101 undefined method `installment` for `Invoice`; did you mean `installments`?; defined at app/models/invoice.rb:8:7
_Checked 2 file(s): 1 error(s), 0 warning(s); 0 constraint finding(s)._
```

## Invariant #1

`Unknown` never produces a diagnostic. Anything not inferable becomes
`Unknown` and stays silent: a false negative is acceptable, a false
positive is not. Classes touched by metaprogramming (`method_missing`,
dynamic `define_method`, DSLs, blocks in the class body, dynamic
superclass, `raise NotImplementedError`) are treated as `open` — no
diagnostic about them. Navigation follows the same rule: no answer is
fine, a wrong answer is not.

## Diagnostics (v0)

| code | severity | what |
|---|---|---|
| E0101 | Error | `undefined method` on an instance of a project class, or on a project CLASS OBJECT (closed ancestor chain on either track) |
| E0102 | Error | wrong arity (positional) |
| E0103 | Error | argument type incompatible with an inline RBS sig; for a Sorbet `sig` param (never an RBI param), only a literal argument is judged, and only where sorbet-runtime provably enforces the sig (`T::Sig` on the class, no `.checked(:never/:tests)`; anywhere under the project root, not only in the checked paths: no hook swallowing `method_added`, no project method named `sig`, no `T::Configuration`/`T::Private` reference but a literal `default_checked_level = :always`, no lock without `sorbet-runtime`; no redefinition of that name through a receiver no constant names, a mixin hook on a module the class mixes in, or a constant alias, no project `is_a?`/`kind_of?`/`instance_of?` on the literal's core class, nor any in a project file outside the checked paths); the receiver must be typed (a sig's declared return types it only when the body's own return is unknown; `X.new` types nothing when a project singleton `new` may answer it), and a `for` index, a nested or splatted multi-assignment target, a pattern or named regexp capture, and every local of a scope with a string `eval`, a `binding` escape, a `local_variable_set` or a singleton method defined on a local types no receiver |
| E0104 | Warning | unresolved constant |
| E0105 | Warning | malformed `#:` comment (the sig is ignored; the method falls back to inference) |
| E0106 | Warning | string literal assigned to a column whose schema type won't take it |
| E0107 | Warning | a local's inferred usage contradicts every candidate type |
| E0108 | Error | operator operand pairing MRI raises `TypeError` on, both operands proven from literals in one scope |
| E0109 | Error | EVERY return point of a method (each reachable explicit `return`, a bare one being `nil`, and each leaf of its reachable implicit tail) is a literal and none fits its own Sorbet `sig` return type (never an RBI's); one non-literal point or one fitting literal keeps it silent, and code after a `return`/`raise` or an `if`/`unless`/`case … else` whose every branch leaves is no return point; same runtime-enforcement gates as E0103 |
| E0001 | Error | syntax error (prism, error-tolerant) |

itaruby reads whatever else exists for free: Tapioca RBIs (`sorbet/rbi/`,
lazily loaded — only the file for the demanded constant is parsed),
`db/schema.rb`/`db/structure.sql`, and inline RBS sigs (`#:`).

## Inline RBS sigs (optional)

```ruby
#: (Integer, ?String, foo: Symbol) -> Array[String]
def build(count, label = nil, foo:)
  # ...
end
```

## Benchmarked against Sorbet

itaruby is measured against Sorbet on four public Rails codebases —
[rails/rails], [mastodon], [discourse], and [gitlab-foss] — on two
dimensions: wall-clock speed and true bugs found. The launch bar for 1.0 is
winning on both, on every one of the four repos.

[rails/rails]: https://github.com/rails/rails
[mastodon]: https://github.com/mastodon/mastodon
[discourse]: https://github.com/discourse/discourse
[gitlab-foss]: https://gitlab.com/gitlab-org/gitlab-foss

Since 2026-10-19 two more public corpora, [zammad] (a Rails monolith) and
[Homebrew/brew] (checked at `Library/Homebrew`, where `sorbet tc` runs as a
mechanical oracle), are gated as drift detectors and sources of findings.
They were not part of the Sorbet round below.

[zammad]: https://github.com/zammad/zammad
[Homebrew/brew]: https://github.com/Homebrew/brew

As of the last measurement round: itaruby is faster on 2 of the 4 repos
(discourse, gitlab-foss) and slower on the other 2 (rails, mastodon) against
`srb tc --typed true`. A reciprocal false-negative audit (240 sampled
candidates, 60 per repo) found zero true positives that Sorbet caught and
itaruby missed. The difference isn't just the engine — it's the model:
Sorbet checks what's annotated, and under `typed: false`, where most
production Rails code lives, it never looks inside a method body. itaruby
infers first and only speaks when it's sure (Invariant #1), so it finds
bugs in code that has never seen a sig.

The annotation-free bench (`scripts/inference-bench.jsonl`, judged by
`scripts/inference-gate.sh`, described in `scripts/inference-bench-README.md`)
asks a different question from the corpus rounds: on twelve self-contained,
gem-free fixtures, does itaruby find real bugs with **zero annotations**,
and does it stay silent on dynamic code that is correct at runtime? MRI is
the judge — every accusation must really raise on the blamed line, every
silence must really exit 0 — and the ledger publishes both directions.
Until 2026-09-21 **Sorbet won two rows**, `extend_singleton_typo` and
`included_hook_class_method_typo`: singleton and hook shapes where the
annotated leg proves a certain `NoMethodError` and itaruby stayed silent.
A blanket fix had been reverted for a measured reason (216/0/12 false
positives on rails/mastodon/discourse); the populations that had to be
indexed first (`mattr_accessor`/`cattr_accessor`, `class << self`
`attr_*`, stdlib module functions, and the rest of the twelve named
mechanisms) were indexed, and the class-object flip closed both rows.
That column now reads zero. Conversely, on the three rows where Sorbet
needs an annotation, the only claim is the narrow one — itaruby does not
false-positive there; each such silence carries a positive control with a
certain typo planted, so silence is never claimed as understanding. The
bench also caught a live Invariant #1 violation once —
`const_missing_namespace`, an E0104 on a namespace defining
`self.const_missing` — fixed the day it was found.

## Ruby LSP addon

`scripts/ruby-lsp-itaruby` plugs itaruby into a running
[ruby-lsp](https://github.com/Shopify/ruby-lsp) session as a diagnostics
source, discovered through ruby-lsp's standard add-on mechanism. On
activation it resolves the `ita` binary and registers as a ruby-lsp
formatter; on first use it spawns one persistent `ita server` process for
the whole session and pulls `textDocument/diagnostic` instead of shelling
out to `ita check` per keystroke. Any failure — missing binary, dead child
process, malformed response — degrades to "no diagnostics" plus a log
message, matching itaruby's own invariant that silence is always safe.
Details and setup: `scripts/ruby-lsp-itaruby/README.md`.

## VS Code extension

`scripts/vscode` is a thin LSP client: starts `ita server` over stdio and
wires it to any open `.rb` file. No bundled binary, no marketplace listing —
build and install locally. Details: `scripts/vscode/README.md`.

## Architecture

```
crates/
├── itaruby_syntax/     # SourceFile (salsa input) + LineIndex; parsing via ruby-prism
├── itaruby_semantic/   # definition index, types, inference, diagnostics
│   ├── types.rs      # Ty (Unknown/Int/Str/.../Instance/Union) — invariant #1
│   ├── index.rs      # file_defs (per file) → project_index (global merge)
│   ├── core.rs       # static table of core methods (Integer/String/Array/...)
│   ├── rbs_comment.rs# parser for `#:` comments
│   └── check.rs      # flow-sensitive walk + diagnostics
├── itaruby_server/     # LSP (lsp-server, synchronous loop, cancellation via salsa)
└── itaruby/            # binary: check + server
```

Incrementality: `file_defs` depends only on its own file's text; editing a
method body without changing its signature produces a structurally
identical `FileDefs`, and salsa's early-cutoff doesn't invalidate the
global index. The LSP's debounce is salsa's cancellation: a new
`didChange` cancels the in-flight query.
For repeated use, run `ita server`: the long-lived LSP process is the
cache — salsa recomputes only what an edit actually invalidates.
`ita check` is deliberately stateless: cold start every run, nothing
written to disk. A persistent result cache was measured and rejected
(2026-08-26): per-file invalidation is unsound in Ruby (any file can
reopen any class, so one edit can change every diagnostic), and a
whole-project snapshot pays ~26% of a run just to learn "nothing
changed" — for a near-zero hit rate in every real workload (CI runs
once per push; the binary version is part of any honest key).

v0 doesn't handle: autoload, refinements, ivar narrowing (narrowing is
local- and parameter-only by design — any method can mutate an ivar), and
block parameter types. `require` is consulted only to decide whether a
stdlib constant is in scope, never to scope the index, which stays
workspace-global. A typo in a core method is conclusive only when the set
of installed gems is provably known; otherwise it stays silent. Everything
here degrades to `Unknown` — never to an error.

## Development

```sh
./scripts/dev setup && ./scripts/dev gates
```

`./scripts/dev setup` prepares the machine (git hooks, release build,
[software-factory], the local issue tracker) and prints which gates run
here. `./scripts/dev gates` runs `scripts/gauntlet-gates.sh` in one gate
box — a worktree under `~/.cache/itaruby/gate-box` that mirrors your tree
(HEAD plus uncommitted changes), one run at a time — so worktrees don't each
grow a cargo `target/`. It runs [software-factory]'s checks,
`cargo test --workspace`, the release build, the mutation probes under
`testdata/`, the unwrap-shape gate, and the performance ceiling — all of
which need only this repository and run on any machine.

[software-factory]: https://github.com/nicolasmelo1/software-factory

A separate gate diffs the checker's output against a private validation
corpus that never leaves the machine that hosts it; that gate needs no
special setup to skip cleanly — `./scripts/dev gates` exits `2` (not `1`)
when it's unavailable, and every other gate still runs and is checked. See
`AGENTS.md` for the exact rules and `.github/CONTRIBUTING.md` for the
contribution workflow.

### The bar, if you're reading the code

The toolchain is pinned in `rust-toolchain.toml` so "compiles here" and
"compiles in CI" are the same claim. The lint policy lives in
`[workspace.lints]` rather than in CI flags, for the same reason:
`clippy::pedantic` is denied and `unsafe_code` is forbidden — the repository
contains no `unsafe` at all. Five lint families are allowed at the
workspace level and each one states its reason in `Cargo.toml`; the rest of
the exceptions are `#[expect]` at call sites, chosen over `#[allow]` so a
suppression that stops being needed fails the build instead of rotting.

Two things a reader usually has to take on faith are checked here instead.
Every `unwrap()` in production source is a ruby-prism downcast inside a
match arm that already proved it — `scripts/unwrap-gate.sh` fails on any
other shape, so "none of these can panic" is a property rather than a
claim. And `scripts/perf-gate.sh` compares criterion medians against
committed ceilings in `scripts/perf-baseline.txt`, because a project whose
launch bar is speed should notice a regression before a reviewer does.

## License

MIT — see `LICENSE`.
