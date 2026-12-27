#!/usr/bin/env python3
"""Generates MATRIX-table.md (section 1 of MATRIX.md) from results.json plus the
hand classification below. Evidence columns are pulled from the probe results."""
import json, os, re, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from probes_def import TCONSTS, TCONSTS_ABSENT  # noqa: E402

ROOT = Path(os.environ.get("PARITY_OUT", HERE.parents[1] / "target/sorbet-parity"))
R = json.loads((ROOT / "results.json").read_text())

CK = "check.rs"
SRC = {
    "lit": f"{CK} `check_sorbet_args`/`contract_breaks` (~4897-4952); E0109 `tail_points`",
    "eff": f"{CK} `effective_sorbet` (~1646), `sig_fill` (~5140), `method_return` (~5013)",
    "grammar": "sorbet_sig.rs `parse_ty_leaf`/`scalar_ty`/`compound_ty_leaf` (270-337)",
    "extract": "sorbet_sig.rs `extract_sig`/`walk_clause_chain`/`extract_clause` (32-115)",
    "inv": "declarations/gems.rbi:112-133 (T namespace inventory)",
    "cw": f"{CK} `closed_world` (~1432), `core_unknown_is_conclusive` (~4548)",
    "rbs": f"{CK} `check_sig_args` (~4851) + `compatible`; narrowing `narrow_of*` (~3078-3265)",
    "rbsparse": "rbs_comment.rs (attr `#:` form)",
    "gate": "runtime_gate.rs; index.rs `sorbet_runtime_unchecked`/`poison_*`",
    "rbi": "index.rs `rbi_method_lookup`(~8042)/`dsl_method_lookup`(~8067)/`gem_reopens`(~9568); check.rs `rbi_escalate`(~4344)",
    "erase": f"{CK} `erase_type_arguments` (~5626)",
    "new": "index.rs `singleton_new_hidden`/`constructed` (new: bind `initialize` sig)",
    "struct": "new: index.rs synthesis of T::Struct props (readers/writers/kw initialize)",
    "enum": "new: index.rs T::Enum `enums do` constants + API",
    "assert": "new: check.rs call arm for `T.let/T.cast/T.must/T.assert_type!/T.bind` (literal first arg)",
    "helpers": "new: index.rs helper facts (abstract!/final!/sealed!/override)",
    "none": "— (no mechanism; static-only)",
    "cfg": "crates/itaruby/src/main.rs:1265-1310 (`sorbet/config --ignore`, ita-9d4)",
    "flow": f"{CK} union receivers never accuse (E0101 needs every member to miss)",
    "dead": f"{CK} contract walk does not skip statically dead branches",
    "coremix": "index.rs `core_mixin_definition`/`core_call_mixin_definitions` + `sorbet_sig_mixin_answer`",
}

# (feature, probes, sorbet-summary, classification, source-key, note)
ROWS = [
 # --- sig DSL
 ("sig param, literal arg (positional/default/kw/kw-opt/nil, singleton, `class << self`, mixin, `sig do`)",
  ["sig_param_literal", "sig_default_param", "sig_kwarg", "sig_kwarg_optional", "sig_param_nil_literal", "sig_singleton_def", "sig_class_shovel_self", "sig_mixin_contract", "sig_do_block_form"],
  "7002", "PARITY", "lit", ""),
 ("sig param, NON-literal arg (variable, call result)", ["sig_param_variable", "sig_param_call_result"], "7002", "PARTIAL", "lit",
  "runtime DOES raise; literal-only by design (24 FPs from inferred evidence). Missing: inferred-certain args"),
 ("sig return, literal tail", ["sig_return_literal"], "7005", "PARITY", "lit", ""),
 ("sig return, non-literal tail", ["sig_return_inferred"], "7005", "PARTIAL", "lit", "runtime raises; literal-only"),
 ("sig types consumer (`returns(Integer)` + `.upcase`)", ["sig_types_consumer"], "7003", "PARTIAL", "cw",
  "fires ONLY in closed world (no Gemfile); every Sorbet project has a Gemfile → silent"),
 ("`void` consumer", ["sig_void"], "7003", "SILENT-SAFE", "eff", "runtime returns VOID sentinel → NoMethodError"),
 ("`*rest` param", ["sig_rest"], "7002", "SILENT-SAFE", "lit", "known FN: rest/kwrest/block drop the whole contract"),
 ("`*rest` method's return", ["sig_rest_return"], "7005", "SILENT-SAFE", "lit", "return contract dropped with params"),
 ("`**kwrest` param", ["sig_kwrest"], "7002", "SILENT-SAFE", "lit", ""),
 ("`&blk` method's return", ["sig_block_return_contract"], "7005", "SILENT-SAFE", "lit", ""),
 ("`T.proc.params(..)` block param types", ["sig_block_param_type"], "7003", "SILENT-SAFE", "grammar", ""),
 ("`T.proc.returns(..)` proc arg", ["sig_proc_type"], "7002", "SILENT-SAFE", "grammar", ""),
 ("`T.proc.bind(String)`", ["sig_bind"], "7003", "SILENT-SAFE", "grammar", "ok variant (receiverless `upcase` in block) silent: no FP"),
 ("`override` incompatible with parent", ["sig_override_incompatible"], "5035", "SILENT-SAFE", "helpers", "runtime raises"),
 ("`override` with no parent", ["sig_override_no_parent"], "5035", "SILENT-SAFE", "helpers", "runtime raises at first call"),
 ("`sig(:final)` method overridden", ["sig_final_method"], "5033", "RUNTIME-GAP", "none", "measured: MRI ran clean"),
 ("`.checked(:never)`", ["sig_checked_never"], "7002", "RUNTIME-GAP", "gate", "ita correctly inert"),
 ("`.on_failure(...)` builder", ["sig_on_failure"], "7002", "SILENT-SAFE", "extract", "unknown builder op rejects the whole sig; runtime still raises"),
 ("`type_parameters(:U)` / `T.type_parameter`", ["sig_type_parameters"], "7003", "SILENT-SAFE", "grammar", ""),
 ("sig on `attr_reader`", ["sig_attr_reader"], "7003", "SILENT-SAFE", "eff", "runtime-wrapped, enforced"),
 ("sig on `attr_writer`", ["sig_attr_writer"], "7002", "SILENT-SAFE", "lit", "runtime raises"),
 ("`module_function` + sig (module-level copy)", ["sig_module_function"], "7002", "RUNTIME-GAP", "eff", "measured: MRI ran clean (copy made before the sig wraps)"),
 ("`T::Sig::WithoutRuntime.sig`", ["sig_without_runtime"], "7002", "RUNTIME-GAP", "extract", "ita correctly ignores"),
 ("`.new` vs `initialize` sig", ["sig_initialize_new"], "7002", "SILENT-SAFE", "new", "known FN; runtime raises"),
 ("arity", ["sig_arity"], "7004", "PARITY", "lit", "E0102 with or without sig"),
 ("sig param name mismatch", ["err_sig_param_name_mismatch"], "5003", "SILENT-SAFE", "extract", "runtime raises at first call"),
 ("unknown type in sig", ["err_sig_unknown_type"], "5002", "PARITY", "inv", "E0104"),
 ("`sig` without `extend T::Sig`", ["sig_without_extend"], "7003", "PARITY", "eff", "E0101 `sig`"),
 ("`class Module; include T::Sig; end`", ["module_include_tsig"], "7002", "PARITY", "coremix", "E0103 on the bug, ok silent (FP-MODTSIG, 2026-12-24)"),
 ("abstract sig with empty body (`def m; end`)", ["sig_abstract_empty_body_noext"], "5021", "PARITY", "lit", "ok silent: no E0109 on the empty abstract body"),
 # --- Types
 ("`T.nilable(X)` param", ["t_nilable_param"], "7002", "PARITY", "grammar", ""),
 ("`T.any(A, B)` param", ["t_any_param"], "7002", "PARITY", "grammar", ""),
 ("`T::Boolean` param", ["t_boolean_param"], "7002", "PARITY", "grammar", ""),
 ("`T.all(A, B)`", ["t_all_param"], "7002", "SILENT-SAFE", "grammar", "runtime raises"),
 ("`T.class_of(X)` param", ["t_class_of_param"], "7002", "SILENT-SAFE", "grammar", ""),
 ("`T.class_of(X)` return consumer", ["t_class_of_return"], "7003", "SILENT-SAFE", "grammar", ""),
 ("`T::Class[X]`", ["t_class_generic_param", "t_class_generic_return"], "7002", "HARMFUL", "inv", "E0104 `T::Class` on correct code"),
 ("`T::Module[X]`", ["t_module_param"], "7002", "SILENT-SAFE", "grammar", ""),
 ("`T::Set[X]`", ["t_set_param", "t_set_return"], "7002", "SILENT-SAFE", "grammar", ""),
 ("`T::Range[X]`", ["t_range_param", "t_range_return", "hier_16"], "7002", "HARMFUL", "inv", "E0104 `T::Range`"),
 ("`T::Enumerable[X]`", ["t_enumerable_param"], "7002", "SILENT-SAFE", "grammar", ""),
 ("`T::Enumerator[X]`", ["t_enumerator_param"], "7002", "HARMFUL", "inv", "E0104 `T::Enumerator`"),
 ("`T::Enumerator::Lazy[X]`", ["t_lazy_param"], "7002", "HARMFUL", "inv", "E0104 `T::Enumerator::Lazy`"),
 ("tuple `[A, B]` param", ["t_tuple_param"], "7002", "SILENT-SAFE", "grammar", "runtime checks tuples element-wise (raised)"),
 ("tuple return consumer", ["t_tuple_return"], "7003", "SILENT-SAFE", "grammar", ""),
 ("shape `{a: A}` param", ["t_shape_param"], "7002", "SILENT-SAFE", "grammar", "runtime checks shapes (raised)"),
 ("shape return consumer", ["t_shape_return"], "-", "SILENT-SAFE", "grammar", "Sorbet also silent; runtime raises"),
 ("nested generics `T::Hash[String, T::Array[Integer]]`", ["t_nested_generic_param"], "-", "SILENT-SAFE", "erase", "Sorbet silent too; runtime erased"),
 ("`T::Array[X]` element of a param", ["sig_generic_param_elem"], "7002", "RUNTIME-GAP", "erase", "runtime checks only `is_a?(Array)`"),
 ("`T::Array[X]` element typing consumers", ["sig_generic_return_elem"], "7003", "RUNTIME-GAP", "erase", "erased deliberately: element type never enforced"),
 ("`T.type_alias`", ["t_type_alias"], "7002", "SILENT-SAFE", "grammar", "alias constant not resolved to its body"),
 ("`T.nilable` return, method called on it", ["t_nilable_return_receiver"], "7003", "RUNTIME-GAP", "flow", "value is non-nil at runtime → clean"),
 ("`T.untyped` return", ["t_untyped_return"], "- (silent)", "PARITY", "eff", "ita BEYOND Sorbet: closed-world E0101 from inference; sig never overrides it"),
 ("`T.noreturn`", ["t_noreturn"], "7005", "SILENT-SAFE", "grammar", "runtime raises"),
 ("`T.anything`", ["t_anything"], "7003", "RUNTIME-GAP", "none", "Sorbet errors even on `x.to_s`; ok variant runs clean"),
 ("`T.self_type`", ["t_self_type"], "7003", "SILENT-SAFE", "grammar", ""),
 ("`T.attached_class`", ["t_attached_class"], "7003", "SILENT-SAFE", "grammar", ""),
 ("core hierarchy compat (Numeric/Comparable/Object/Kernel/Proc/Float/Rational/Range/Class/Module/Enumerable/T.untyped/T.anything, 28 types)",
  [f"hier_{i:02d}" for i in range(28) if i != 16], "-", "PARITY", "grammar", "all 27 ok variants silent: no FP"),
 ("contract accused inside statically dead `if false`", ["hier_06", "hier_07", "hier_10", "hier_13", "hier_18", "hier_21", "hier_22"], "7006 (dead code, not 7002)", "HARMFUL", "dead",
  "E0103 on a call that never runs; Sorbet reports dead code instead"),
 # --- Structs/enums
 ("T::Struct prop type at `new`", ["struct_prop_type"], "7002", "PARITY", "struct", "literal only"),
 ("T::Struct missing required prop", ["struct_missing_required"], "7004", "PARITY", "struct", ""),
 ("T::Struct unknown kwarg", ["struct_unknown_kwarg"], "7004", "PARITY", "struct", ""),
 ("T::Struct reader type / default / factory", ["struct_reader_type", "struct_default_factory"], "7003", "PARITY", "struct",
  "only on the `.new(...)` expression itself: `from_hash` and `with` validate nothing"),
 ("T::Struct `const` has no writer", ["struct_const_no_writer"], "7003", "PARITY", "struct", ""),
 ("T::Struct nilable prop", ["struct_nilable_prop"], "7003", "PARITY", "struct", "only when the `.new(...)` it is read from leaves the prop out"),
 ("T::Struct setter type", ["struct_setter_type"], "7002", "PARITY", "struct", "literal only"),
 ("T::ImmutableStruct", ["immutable_struct"], "7002", "PARITY", "struct", ""),
 ("T::InexactStruct", ["inexact_struct"], "-", "PARITY", "struct", "runtime raises"),
 ("T::Enum unknown member", ["enum_unknown_member"], "5002", "PARITY", "inv", "E0104"),
 ("T::Enum `values`", ["enum_api"], "7003", "PARITY", "struct", "closed world only: E0101 on a core receiver"),
 ("T::Enum exhaustiveness (`T.absurd`)", ["enum_exhaustive_absurd"], "7026", "RUNTIME-GAP", "none", "only Spades passed; runs clean"),
 # --- Generics
 ("`extend T::Generic` + `type_member` (any use)", ["generic_type_member", "generic_type_template", "generic_variance_on_class"], "7003", "HARMFUL", "inv",
  "E0104 `T::Generic` on correct code; underlying consumer typing absent"),
 ("generic arg mismatch `Box[Integer].new(\"a\")`", ["generic_arg_mismatch"], "7002", "RUNTIME-GAP", "none", "runtime erased → clean"),
 ("`type_member` upper bound / fixed", ["generic_upper_bound", "generic_fixed"], "5060/7002", "RUNTIME-GAP", "none", "runtime clean"),
 # --- Helpers
 ("`extend T::Helpers` (abstract!/interface!/sealed!/final!/mixes_in_class_methods/requires_ancestor)",
  ["abstract_instantiate", "final_class_subclass", "sealed_subclass_other_file", "mixes_in_class_methods", "sig_abstract_method", "sig_abstract_empty_body"],
  "various", "HARMFUL", "inv", "E0104 `T::Helpers` on correct code"),
 ("abstract class instantiated", ["abstract_instantiate"], "6007", "SILENT-SAFE", "helpers", "runtime raises"),
 ("`final!` class subclassed", ["final_class_subclass"], "5047", "SILENT-SAFE", "helpers", "runtime raises at definition"),
 ("`sealed!` subclassed in another file", ["sealed_subclass_other_file"], "5050", "SILENT-SAFE", "helpers", "runtime raises"),
 ("mixes_in_class_methods: unknown class method", ["mixes_in_class_methods"], "7003", "SILENT-SAFE", "helpers", "ok `C.cm` silent: no FP"),
 ("abstract method not implemented", ["sig_abstract_method"], "5023", "RUNTIME-GAP", "none", "MRI clean until called"),
 ("`requires_ancestor`", ["requires_ancestor"], "7003", "RUNTIME-GAP", "none", "runtime clean"),
 # --- Assertions
 ("`T.let` local/const/cvar literal mismatch", ["t_let_local", "t_let_constant", "t_let_cvar"], "7007", "SILENT-SAFE", "assert", "runtime raises; literal-certain"),
 ("`T.let` types consumer", ["t_let_types_consumer"], "7003", "SILENT-SAFE", "assert", "runtime-checked → an enforced contract"),
 ("`T.let` widen: later reassignment (local 7001 / ivar 7013)", ["t_let_widen_local", "t_let_ivar"], "7001/7013", "RUNTIME-GAP", "none", "T.let checks only the initial value"),
 ("`T.cast`", ["t_cast"], "- (silent)", "HARMFUL", "assert",
  "closed-world E0101 on `1.upcase` disappears behind `T.cast(1, String)`; runtime raises at the cast (escape hatch; Sorbet silent too)"),
 ("`T.must(nil)` / `T.must_because`", ["t_must", "t_must_because"], "- (silent)", "SILENT-SAFE", "assert", "runtime raises; Sorbet silent too"),
 ("`T.bind`", ["t_bind"], "-", "SILENT-SAFE", "assert", "runtime raises"),
 ("`T.unsafe`", ["t_unsafe"], "- (silent)", "SILENT-SAFE", "assert", "explicit opt-out; hides ita's own closed-world E0101 by design"),
 ("`T.assert_type!`", ["t_assert_type"], "7007", "SILENT-SAFE", "assert", "runtime raises"),
 ("`T.absurd` over `T.any`", ["t_absurd_union"], "7026", "RUNTIME-GAP", "none", "runs clean"),
 ("`T.reveal_type`", ["t_reveal_type"], "7014", "SILENT-SAFE", "none", "debug aid only"),
]
# Flow typing over inferred unions
for k in ["is_a", "kind_of", "instance_of", "is_a_early_return", "is_a_ternary_else", "case_when_class", "nil_q", "truthy", "and_and",
          "bang_bang_and", "or_default", "safe_nav", "early_raise", "next_in_loop", "assign_in_cond", "ivar_narrow"]:
    ROWS.append((f"flow (inferred union receiver): `{k}`", [f"flow_inferred_{k}"], "7003 on unguarded", "RUNTIME-GAP", "flow",
                 "unguarded union receiver: raises only for some values; ok variant silent"))
SIG_FLOW = ["is_a_early_return", "is_a_ternary", "and_and", "bang_bang", "assign_in_cond", "unless_nil", "case_when",
            "local_is_a_early_return", "local_unless_return_nil", "local_ternary_else", "local_if_truthy", "local_or_default",
            "local_early_raise", "local_case_in"]
for k in SIG_FLOW + ["rbs_as_cast"]:
    ROWS.append((f"narrowing → `sig` param: `{k}`", [f"flowcall_sig_{k}"], "7002 on literal", "PARITY", "lit", ""))
HARM_RBS = {"and_and", "bang_bang", "case_when", "local_is_a_early_return", "local_or_default"}
for k in SIG_FLOW + ["rbs_as_cast"]:
    cl = "HARMFUL" if k in HARM_RBS else "PARITY"
    ROWS.append((f"narrowing → `#:` param: `{k}`", [f"flowcall_rbs_{k}"], "7002 on literal", cl, "rbs",
                 "E0103 `got String | nil`/`Integer | String` on correct code" if cl == "HARMFUL" else ""))
ROWS += [
 ("RBS `#:` param, literal", ["rbs_param"], "7002", "PARITY", "rbs", "NB: runs clean under MRI — `#:` already a static-only contract"),
 ("RBS `#:` param, inferred var", ["rbs_param_inferred_var"], "7002", "PARITY", "rbs", "judges INFERRED types"),
 ("RBS `#:` return literal", ["rbs_return"], "7005", "SILENT-SAFE", "rbs", ""),
 ("RBS `#:` types consumer", ["rbs_types_consumer"], "7003", "PARTIAL", "cw", "closed world only"),
 ("RBS `#: Integer` above `attr_reader` (Sorbet's accepted form)", ["rbs_attr_above"], "7003", "SILENT-SAFE", "rbsparse", "attr type not read"),
 ("RBS trailing `attr_reader :x #: Integer`", ["rbs_attr"], "7003 + 7007 on ok too", "SILENT-SAFE", "rbsparse", "RBS inline form (ruby/rbs docs/inline.md); Sorbet 0.6.13437 reads it as `T.let(attr_reader(:x), Integer)` and rejects ok too; ita silent since 2026-12-25, attr type not read: the old E0105 was a false positive on both variants"),
 ("RBS method form `#: -> Integer` above `attr_reader`", ["rbs_attr_sig_style"], "3550 on ok too", "SILENT-SAFE", "rbsparse",
  "both sides carry the form Sorbet rejects (3550) on purpose; they differ by the call. ita reads no attr type: the Integer#upcase MRI raises on is missed"),
 ("RBS param of an RBI-only superclass", ["rbs_rbi_superclass_compat"], "7002", "PARITY", "rbs", "TRIAGE shape no longer FPs here"),
 # Files/config
 ("`# typed: ignore`", ["sigil_ignore"], "skips file", "PARTIAL", "cfg", "ita still checks (CW E0101, runtime-true)"),
 ("`# typed: false`", ["sigil_false"], "5002 only", "PARTIAL", "cfg", "ita also reports E0101 (runtime-true)"),
 ("`# typed: strict` missing sig / ivar without T.let", ["sigil_strict_missing_sig", "sigil_strict_ivar_tlet"], "7017/7043", "RUNTIME-GAP", "none", "lint"),
 ("`# typed: strong` T.untyped", ["sigil_strong_untyped"], "7018", "RUNTIME-GAP", "none", "lint"),
 ("`sorbet/config --ignore`", ["config_ignore_dir"], "skips", "PARITY", "cfg", "verified also with a file-level --ignore"),
 ("gem RBI: unknown method on gem namespace", ["rbi_gem_unknown_method"], "7003", "SILENT-SAFE", "rbi", "gem namespaces stay open"),
 ("gem RBI: return types consumer", ["rbi_gem_return_types_consumer"], "7003", "SILENT-SAFE", "rbi", "open world (core receiver)"),
 ("gem RBI: param contract", ["rbi_gem_param_contract"], "7002", "RUNTIME-GAP", "rbi", "an RBI is never runtime-checked"),
 ("DSL RBI (AR columns): unknown attribute", ["rbi_dsl_columns"], "7003", "SILENT-SAFE", "rbi", "RBI opens the class (`gem_reopens`)"),
 ("DSL RBI column type consumer", ["rbi_dsl_column_type"], "7003", "SILENT-SAFE", "rbi", ""),
 ("shim RBI reopening core (`String#blank?`)", ["rbi_shim_core_ext"], "7003", "PARTIAL", "rbi", "shim silences correct use (ok_s CW accuses) but opens String: typo lost"),
 ("shim RBI for a define_method method", ["rbi_shim_project_method"], "7003", "SILENT-SAFE", "rbi", ""),
 ("`todo.rbi`", ["rbi_todo_const"], "5002", "PARITY", "rbi", "ok silent, ok_s E0104: RBI helps"),
 ("`hidden-definitions`", ["rbi_hidden_definitions"], "7003", "PARTIAL", "rbi", "helps (ok_s accuses) but opens class: typo lost"),
 ("`sorbet/rbi/annotations`", ["rbi_annotations"], "7003", "PARTIAL", "rbi", "helps (ok_s E0104) but typo lost"),
 # Errors
 ("7003 on core receiver", ["err_7003_no_method"], "7003", "PARTIAL", "cw", "closed world only (any Gemfile disables)"),
 ("5002 unresolved constant", ["err_5002_unresolved_const"], "5002", "PARITY", "inv", "E0104 (warning)"),
 ("7006 dead code", ["err_7006_dead_code", "err_7019_7026"], "7006", "RUNTIME-GAP", "none", "lint"),
 ("7034 unnecessary `&.`", ["err_7034_unneeded_safe_nav"], "7034", "RUNTIME-GAP", "none", "lint"),
 ("7004 core arity", ["err_arity_core"], "7004", "PARITY", "lit", "E0102"),
]
# T constants: ok references the constant, bug a member under it that does not exist.
# Measured 2026-12-22 at 5df94d0: every ok side silent (the 2026-10-20 HARMFUL rows are fixed).
for c in TCONSTS:
    ROWS.append((f"`{c}` reference", [f"tconst_{c.replace('::', '_')}"], "5002", "PARITY", "inv",
                 "E0104 on `NoSuchThing` under it, ok silent"))
for c in TCONSTS_ABSENT:
    ROWS.append((f"`{c}` (not in sorbet-runtime 0.6.13437)", [f"tconst_absent_{c.replace('::', '_')}"], "5002", "PARITY", "inv",
                 "E0104, MRI NameError"))
# Every recorded probe has a row: a probe outside the table is a regression nobody reads.
_unclassified = sorted(set(R) - {p for row in ROWS for p in row[1]})
assert not _unclassified, f"probes without a matrix row: {_unclassified}"


def ita_s(r, key="ita"):
    return "; ".join(f"{d['code']}@{d['line']} {d['message'][:60]}" for d in r[key]) or "silent"


def ev(probes):
    out = []
    for p in probes[:3]:
        rec = R[p]
        b, o = rec.get("bug", {}), rec.get("ok", {})
        srb = ",".join(re.findall(r"srb\.help/(\d+)", "\n".join(b.get("srb", [])))) or "-"
        mri = b.get("mri")
        mri = "n/a" if mri is None else ("clean" if mri["rc"] == 0 else "raises")
        cwb = "" if ita_s(b) == ita_s(b, "ita_cw") else f" (CW: {ita_s(b, 'ita_cw')})"
        cwo = "" if ita_s(o) == ita_s(o, "ita_cw") else f" (CW: {ita_s(o, 'ita_cw')})"
        s = f"`probes/{p}`: bug srb {srb}, MRI {mri}, ita {ita_s(b)}{cwb}; ok ita {ita_s(o)}{cwo}"
        if "bug_s" in rec and ita_s(rec["bug_s"], "ita_cw") != ita_s(b, "ita_cw"):
            s += f"; bug_s (stripped) CW ita {ita_s(rec['bug_s'], 'ita_cw')}"
        if "ok_s" in rec and ita_s(rec["ok_s"]) != ita_s(o):
            s += f"; ok_s ita {ita_s(rec['ok_s'])}"
        out.append(s)
    if len(probes) > 3:
        out.append(f"(+{len(probes) - 3} more probes)")
    return "<br>".join(out)


def mri_col(probes):
    vals = set()
    for p in probes:
        m = R[p].get("bug", {}).get("mri")
        vals.add("n/a" if m is None else ("clean" if m["rc"] == 0 else "raises"))
    return "/".join(sorted(vals))


def ita_col(probes):
    b = any(R[p]["bug"]["ita"] for p in probes)
    o = any(R[p]["ok"]["ita"] for p in probes)
    return f"bug: {'diag' if b else 'silent'}; ok: {'DIAG' if o else 'silent'}"


lines = ["| # | Feature | Sorbet (bug) | MRI+sorbet-runtime (bug) | itaruby | Class | Evidence | itaruby source |",
         "|---|---|---|---|---|---|---|---|"]
counts = {}
for i, (feat, probes, srb, cl, src, note) in enumerate(ROWS, 1):
    for p in probes:
        assert p in R, p
    counts[cl] = counts.get(cl, 0) + 1
    ita = ita_col(probes) + (f" — {note}" if note else "")
    lines.append(f"| {i} | {feat} | {srb} | {mri_col(probes)} | {ita} | **{cl}** | {ev(probes)} | {SRC[src]} |")
(ROOT / "MATRIX-table.md").write_text("\n".join(lines) + "\n")
print(counts, sum(counts.values()))
