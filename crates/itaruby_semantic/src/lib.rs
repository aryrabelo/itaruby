//! Semantic layer: definition index, type inference, diagnostics.

pub mod check;
pub mod core;
pub mod declarations;
pub mod discovery;
pub mod index;
pub mod open_world;
pub mod props;
pub mod rbi;
pub mod rbs_comment;
pub mod runtime_gate;
pub mod schema;
pub mod sorbet_sig;
pub mod structure_sql;
pub mod types;

pub use check::{
    call_stats, check_file, check_file_dark, constraint_report, definition_at, hover_at, ty_name,
    CallStats, ConstraintOutcome, DarkSingleton, DarkVerdict, DefSite, HoverInfo, MethodHover,
};
pub use discovery::{find_upward_dir, itaignored, path_is_ignored, project_root, project_walk, sorbet_ignore_entries, upward_start, wire_declaration_sources, DiscoveredSources};
pub use index::{ancestor_walks, core_methods_of, file_defs, project_consts, project_index, rbi_core_methods, rbi_files_parsed_count, stdlib_singleton_method, Blocker, FileDefs, OpenReason, ProjectIndex};
pub use itaruby_syntax::{LineIndex, SourceFile};
pub use types::{
    ConstraintCall, ConstraintProof, Diagnostic, Severity, Ty, E0107_CONSTRAINT_CONTRADICTION,
    E0108_OPERAND_TYPE_MISMATCH, E0109_RETURN_TYPE_MISMATCH,
};

/// The concrete database. All queries take `&dyn salsa::Database`.
pub type Db = salsa::DatabaseImpl;

/// Singleton input: every `.rb` file in the workspace. `project_index`
/// derives from this; the server updates it on file create/delete.
#[salsa::input(singleton)]
pub struct ProjectFiles {
    #[returns(ref)]
    pub files: Vec<SourceFile>,
}

/// Singleton input (H4): the `.rb` files `sorbet/config`'s `--ignore`
/// excludes from TYPECHECKING. Sorbet's `--ignore` means "don't check
/// these", never "they don't exist at runtime", so they are still read —
/// but as SUPPRESSION-ONLY evidence, never as `ProjectFiles`:
/// - never checked, so no diagnostic (parse errors included) is ever
///   reported inside them;
/// - a constant they define only silences E0104 elsewhere
///   (`index::ignored_aware_index`, consulted by `check_const_ref` right
///   before it would emit) and keeps typing as `Ty::Unknown`;
/// - a project class/module they reopen, and any core class they reopen
///   or pollute, is forced open (`index::apply_ignored_openness`).
///
/// They never intern a class into `project_index`, so a fixture stub
/// named like a gem or project class can never close a name and enable a
/// new E0101/E0102/E0103/E0108/E0109. Absent (no `sorbet/config`, or no
/// `--ignore` match) is zero cost and byte-identical to before.
#[salsa::input(singleton)]
pub struct IgnoredFiles {
    #[returns(ref)]
    pub files: Vec<SourceFile>,
}

/// Singleton input: `ita check --trust-sigs`. The project's owner declares
/// every Sorbet `sig` true, so one is a contract even where sorbet-runtime
/// is not proven to enforce it. Only that flag wires it: never the LSP, and
/// never a project's own `sorbet/config`.
#[salsa::input(singleton)]
pub struct TrustSigs {
    pub on: bool,
}

/// Singleton input: `db/structure.sql`'s `SourceFile`, when a project has
/// no `db/schema.rb` (bead ita-muf; corpus-b is the reference corpus — a
/// real Postgres dump, no `schema.rb` at all). Deliberately separate from
/// `ProjectFiles`: this `SourceFile` is never pushed into that vec, so
/// nothing in this crate can ever run `file_defs`/`check_file`/prism over
/// it — declarations-only by construction, not by a diagnostic-time
/// filter (`db/schema.rb`'s `declarations_only` list in
/// `crates/itaruby/src/main.rs` doesn't apply here and doesn't need to).
/// See `structure_sql.rs` for the parser and `index.rs::project_index` for
/// how this and a `db/schema.rb` found inside `ProjectFiles` are mutually
/// exclusive — `schema.rb` always wins when both are wired.
#[salsa::input(singleton)]
pub struct StructureSqlProject {
    pub file: SourceFile,
}

/// Singleton input: `constant name -> EVERY declaring .rbi file` (bead
/// ita-vto, extended to a union by bead ita-k9j.3), the phase-1 map
/// `rbi::build_rbi_index` produces by scanning a client project's own
/// `sorbet/rbi/**/*.rbi` (Tapioca output) — never set when no such
/// directory is discovered, matching every other discoverable-
/// declaration-source contract in this crate (absent input, zero cost).
/// `Vec`, not a single `PathBuf`: a name redeclared across several
/// files — a stub reopening plus the real declaration, or several gems
/// each reopening the same core class — is a real reopening at runtime,
/// so every consumer must union all of them, never pick one arbitrarily
/// (see `rbi::RbiIndex`'s doc comment for the measured hazard this
/// fixes). Consumed lazily, one constant at a time, by
/// `check.rs::Checker::check_const_ref` via `index::rbi_declares`; see
/// that function's doc comment for the full contract.
#[salsa::input(singleton)]
pub struct RbiProject {
    #[returns(ref)]
    pub map: std::collections::HashMap<String, Vec<std::path::PathBuf>>,
}

/// Singleton input: constant name -> `.rbi` files, wider than `RbiProject`
/// and read ONLY to keep E0104 silent (`check.rs::const_proven_elsewhere`).
/// On top of `RbiProject`'s names it carries every `.rbi` the project keeps
/// outside `sorbet/rbi` (Sorbet reads those too: brew's `extend/ENV.rbi`)
/// and every name a qualified value write proves
/// (`rbi::RbiIndex::written_names`). Apart from `RbiProject` on purpose:
/// that map also softens E0101 by key presence (`gem_reopens`), which a
/// wider key set would do to project classes. Absent when it would add
/// nothing.
#[salsa::input(singleton)]
pub struct RbiConstProofs {
    #[returns(ref)]
    pub map: std::collections::HashMap<String, Vec<std::path::PathBuf>>,
}

/// Singleton input: core namespace name -> EVERY `.rbi` file that reopens
/// it (w12 closure, Tapioca closed world). The second map `rbi::build_rbi_index`
/// harvests in the same phase-1 line scan as `RbiProject`'s constants —
/// no extra pass. Absent (no client `sorbet/rbi`) is zero cost; the parse
/// it feeds (`index::rbi_core_methods`) only ever runs inside
/// closed-world's conclusive core lookup, so open-world projects never
/// pay for it.
#[salsa::input(singleton)]
pub struct RbiCoreReopenings {
    #[returns(ref)]
    pub map: std::collections::HashMap<String, Vec<std::path::PathBuf>>,
}

/// Singleton input (W11, Tapioca open world): the `.rbi` files that
/// reopen a namespace on a core receiver's method chain (`BasicObject`
/// and `::`-rooted headers included, see `rbi::RbiIndex`), plus the files
/// declaring a type-test override or a `method_missing`. Wired whenever a
/// `sorbet/rbi` tree has either; read only when `TapiocaEvidence` is
/// wired, so every other run is byte-identical with or without it.
#[salsa::input(singleton)]
pub struct RbiOpenWorld {
    #[returns(ref)]
    pub chain_reopenings: std::collections::HashMap<String, Vec<std::path::PathBuf>>,
    #[returns(ref)]
    pub type_test_files: Vec<std::path::PathBuf>,
}

/// Singleton input (W11): closed world was proven from Tapioca evidence,
/// not from the absence of gems. Wired by `ita check` only, next to
/// `ClosedWorld`, when at least one checked root is a Bundler project
/// whose evidence is complete (`open_world::lock_evidence` and
/// `open_world::unloaded_core_hazard`). Its presence turns on the
/// open-world rules of the conclusive core lookup (`check.rs`,
/// `open_world_silences`): the receiver must be exact, the stdlib's core
/// extensions and every RBI mixin into the chain are read, and
/// `curated_names` — the chain methods the source-audited gems Tapioca
/// never writes an RBI for (`open_world::CURATED_GEMS`) add — stay
/// silent. Absent, the lookup is exactly what it was.
#[salsa::input(singleton)]
pub struct TapiocaEvidence {
    #[returns(ref)]
    pub curated_names: std::collections::HashSet<String>,
    /// What the installed source of every chain-touching gem, and every
    /// project file this run does not load, adds to the core chain,
    /// name-keyed (`open_world::Harvest`).
    #[returns(ref)]
    pub harvest: open_world::Harvest,
}

/// Singleton input: closed-world mode (bead ita-2ve). Wired to `true`
/// ONLY by `ita check`, after it proved every checked root is safe one of
/// two ways: no `Gemfile`/`Gemfile.lock`/`*.gemspec` exists upward of it,
/// OR a `Gemfile.lock` exists and Tapioca coverage is complete — every
/// gem in its GEM/specs sections has a `sorbet/rbi/gems/<name>@*.rbi`, so
/// the monkeypatches gems make to core classes are exactly what those
/// RBIs declare (w12 closure; discovery lives in the binary,
/// `crates/itaruby/src/main.rs`, same layering as `StructureSqlProject`).
/// Absent — `ita server`, LSP, library tests that don't opt in — means
/// OFF, and every behavior it gates (core-class narrowing, the conclusive
/// core lookup) is byte-identical to v0: silence (invariant #1). With it
/// on, an unknown method on a concrete core receiver can conclude E0101
/// only when the project also never reopened the class and no gem RBI
/// declares the method (see `check.rs`'s `core_unknown_is_conclusive`).
#[salsa::input(singleton)]
pub struct ClosedWorld {
    pub enabled: bool,
}

/// Singleton input (issue #6, FP-A): the loaded files that sit below a
/// `Gemfile`/`Gemfile.lock`/`*.gemspec` NESTED inside a checked root — a
/// monorepo checked from a root with no Gemfile of its own, whose app
/// lives in `core/` beside `core/Gemfile`. `ClosedWorld` was proven for the
/// root only (discovery walks upward), so it says nothing about the gems
/// those files run with: for them the conclusive core lookup stays off,
/// exactly as if `core/` had been checked as its own root. Wired by `ita
/// check` only, beside `ClosedWorld`; absent means no file is exempt.
#[salsa::input(singleton)]
pub struct GemScopedFiles {
    #[returns(ref)]
    pub paths: std::collections::HashSet<std::path::PathBuf>,
}
