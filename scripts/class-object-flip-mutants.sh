#!/usr/bin/env bash
# Two-sided proof for the class-object E0101 flip (2026-09-21) and for
# every mechanism the flip stands on. AGENTS.md, binding: the probes
# proving each side live next to the instrument, never only narrated —
# this file is where the mutation matrix lives instead of in a commit
# message.
#
# The flip turned a conclusive `MethodLookup::NotFound` on the
# class-object track into a diagnostic. `lookup_singleton` owns the
# open-ancestor guard; `lookup_singleton_rbi` only softens its verdict.
# Every mutant below removes exactly ONE load-bearing decision — either
# one of the mechanisms that emptied the public-corpus residue, or the
# flip's emission/lookup guard — and must be ACCUSED by a NAMED test.
# A green mutant needs a missing control or a structural redundancy
# proof, never a waived mutant (AGENTS.md).
#
#   CO-A  `extended_module_surface` reverts to reading only the extended
#         module's OWN method map (the pre-ita-xta shallow read)
#         -> extend_module_include_resolves_transitively must fail:
#            `extend Translation` reaches `model_name` only through
#            `Translation`'s own `include Naming`
#   CO-B  the OPEN-ancestor arm of that same walk is cut
#         -> extend_open_module_never_accuses must fail: an unreadable
#            module in the extended ancestry must make the surface
#            unknown, never empty
#   CO-C  `core_object_instance_surface` goes back to `Class`/`Module`
#         only (the pre-ita-obx chain)
#         -> core_ext_object_reopening_resolves_on_the_class_object_track
#            must fail: `class Object; def obx_in?` is on every class
#            object's dispatch
#   CO-D  the `include Singleton` softening is cut
#         -> singleton_mixin_instance_never_accuses must fail
#   CO-E  that softening loses its NAME gate and softens every name
#         -> singleton_mixin_typo_accuses_after_the_flip must fail: the
#            misspelling is not one of the three the mixin installs
#   CO-F  block-nested class/module definitions stop being registered
#         -> block_nested_class_registers_at_its_lexical_path must fail:
#            the name falls back to an unrelated top-level stub
#   CO-G  the registered fragment is born CLOSED instead of open
#         -> block_nested_class_registers_at_its_lexical_path must fail
#            on its openness assertion: a body this walk never read is
#            not a surface anyone may conclude from
#   CO-H  the `define_singleton_method` install arm of the extended hook
#         is cut
#         -> define_singleton_method_hook_lands_on_the_extenders_class_object
#            must fail: the name stops being filed and the call accuses
#   CO-I  the hook's base-ESCAPE opacity check is cut
#         -> hook_base_escaping_into_a_block_opens_the_extender must
#            fail: installs inside a nested block become invisible and
#            the extender reads as a closed surface
#   CO-J  the def-body bare `eval` arm is cut
#         -> def_body_eval_opens_the_enclosing_class must fail
#   CO-K  `self` in a rebindable block types as the enclosing class again
#         (since 2026-12-28 that typing, not the guard, covers `self.x`)
#         -> self_receiver_in_a_rebindable_block_is_never_accused must
#            fail: `self.x = v` inside a `define_method` block is blamed
#            on the lexically enclosing class object
#   CO-L  the `queue_classic` -> `QC` override entry is cut
#         -> queue_classic_reopen_needs_the_exception_table_and_stays_silent
#            must fail: the lock name and the constant share no letters,
#            so the key can never pair them
#   CO-M  `BigDecimal` drops out of the gem Kernel table
#         -> bundled_gem_kernel_conversion_function_stays_silent must
#            fail
#   CO-N  an `include` inside `class << self` goes back to the INSTANCE
#         track
#         -> sclass_include_arity_is_checked must fail: the method that
#            carried E0102 was the singleton-included one
#   CO-O  the string-source pass loses its BARE-STUB gate and opens every
#         same-named class
#         -> string_source_definition_never_opens_a_real_class must fail
#   CO-P  the string-source pass is not run at all
#         -> string_source_definition_opens_a_bare_stub must fail
#   CO-Q  THE FLIP: the class-object E0101 emission is cut
#         -> extend_typo_accuses_on_the_class_object_track must fail
#   CO-R  THE LOOKUP GATE: singleton lookup ignores an open ancestor
#         -> unrecognized_class_body_call_keeps_the_receiver_open must
#            fail its diagnostic assertion: Widget.load_nmae gets E0101.
#         The shipped test also requires E0101 for the same typo on a
#         closed receiver, so blanket silence cannot pass.
#   CO-S  the namespace-only pass (issue #6, FP-B) is not run
#         -> namespace_only_module_stays_open must fail: forem's
#            `Honeycomb.add_field` shape reads as a closed, empty module
#            again and accuses at 10:15 and 15:9
#   CO-T  that pass loses its TOP-LEVEL check: it collects every proper
#         prefix of a nested path instead of only the first segment
#         -> nested_namespace_module_still_accuses must fail: the
#            project's own `Sigil::Util` stops accusing (the shape of
#            discourse's audited `DiffUtils` true positives)
#   CO-U  it loses its NESTED-DEFINITION check: every top-level path is
#         a candidate, nested or not
#         -> constants_only_module_still_accuses must fail: a constant
#            holder reads as a reopened namespace
#   CO-V  it loses its MODULE check
#         -> namespace_only_class_still_accuses must fail
#   CO-W1..W5  `carries_own_surface` stops counting one surface kind
#         each (instance methods, module methods, include, prepend,
#         extend)
#         -> namespace_module_with_own_methods_still_accuses (W1, W2) or
#            namespace_module_with_mixins_still_accuses (W3..W5) must
#            fail: each fixture module carries exactly one kind
#   CO-X1 the core-reopening consult stops reading the reopening's
#         INCLUDES (brew's `class Module; include T::Sig`, 2026-10-19)
#         -> core_reopening_mixin_resolves_on_the_class_object_track must
#            fail: `MrmPlank.mrm_sig` reaches the method only through
#            `class Module; include MrmSigs`
#   CO-X2 it stops reading the reopening's PREPENDS
#         -> core_reopening_mixin_resolves_on_the_class_object_track must
#            fail on `MrmPlank.mrm_first`
#   CO-X3 it goes fail-closed: an unresolved or OPEN mixin answers
#         Inconclusive (the variant measured to blind rails' whole
#         class-object track through `include ActiveSupport::Tryable`)
#         -> core_reopening_open_mixin_never_blinds_the_class_object_track
#            must fail: the name nothing defines goes silent
#   CO-X4 it skips an OPEN mixin instead of reading its literal defs
#         (brew's declared-open `T::Sig`, whose `sig` is literal in the
#         vendored sorbet-runtime)
#         -> core_reopening_open_mixin_never_blinds_the_class_object_track
#            must fail: `MrmPier.mrm_literal` accuses
#   CO-X5 it loses its NAME key and answers any method the mixin defines
#         -> core_reopening_mixin_typo_still_accuses must fail: the
#            misspelling resolves to the mixin's one method
#   CO-X6 the declared-`T::Sig` answer loses its NAME key and answers
#         any name behind `T::Sig` (FP-MODTSIG, 2026-12-24)
#         -> core_reopening_tsig_typo_still_accuses must fail: the
#            misspelled `MttPlank.sigg` goes silent
#   CO-X7 the core-reopening consult stops answering `sig` behind the
#         declared `T::Sig` (the pre-FP-MODTSIG literal-only read)
#         -> core_reopening_tsig_answers_sig_without_vendored_runtime must
#            fail: `class Module; include T::Sig` leaves `sig` E0101
#   CO-Z9 the call-form consult stops answering it
#         -> core_call_tsig_answers_sig_without_vendored_runtime must fail:
#            `Module.include(T::Sig)` leaves `sig` E0101
#   CO-Y1 the INSTANCE track stops consulting the project's core
#         reopenings (issue #6 FP-O, zammad's `module Kernel; def __`)
#         -> project_kernel_reopening_resolves_on_the_instance_track must
#            fail: the receiverless `__("Close")` is E0101 again
#   CO-Y2 the shared core-chain consult loses its NAME key on the
#         reopening's own methods
#         -> project_kernel_reopening_undefined_name_still_accuses must
#            fail: `fpo_absent` resolves to the reopening's `__`
#   CO-Z1 the CALL-form consult (issue #6, FP-E: `Module.prepend(M)`)
#         stops reading prepends
#         -> core_call_mixin_resolves_on_the_class_object_track must fail:
#            `CcmPlank.ccm_inject` is gitlab's `prepend_mod_with` shape
#   CO-Z2 it stops reading includes
#         -> core_call_mixin_resolves_on_the_class_object_track must fail
#            on `CcmPlank.ccm_shared`
#   CO-Z3 the collector loses its `send(:prepend, M)` unwrap
#         -> core_call_mixin_resolves_on_the_class_object_track must fail
#            on `CcmBeam.ccm_sent`
#   CO-Z4 the call-form consult loses its NAME key
#         -> core_call_mixin_typo_still_accuses must fail
#   CO-Z5 the collector records `Module.extend(M)` as an include
#         -> core_call_extend_still_accuses must fail: M lands on
#            `Module`'s own singleton, not on class objects
#   CO-Z6 the consult stops checking what the receiver resolves to
#         -> core_call_mixin_shadowed_receiver_still_accuses must fail:
#            `CcmBox::Module.prepend` reads as the core link
#   CO-Z7 the consult stops matching the record's link
#         -> core_call_class_mixin_skips_module_objects must fail:
#            `Class.include(M)` reaches a module object
#   CO-Z8 a link tier stops reading an unproven load order as no answer
#         (review of #25: a later keyword `prepend` shadows an earlier
#         `Module.prepend`)
#         -> core_call_mixin_order_unproven_stays_silent must fail: the
#            call-first reading judges `cco_size(2, 3)` a false E0102
#   CO-FG1 the walker stops reading the `prepended` hook's `class << base`
#         (issue #6, FP-G: spree's `Spree::ServiceModule::Base`)
#         -> base_singleton_hook_resolves_on_the_class_object_track must
#            fail: `FpgCreate.fpg_call` is E0101 again
#   CO-FG2 `class << base; include M` stops being read as an edge
#         -> base_singleton_hook_include_arity_is_checked must fail: the
#            zero-argument `fgi_find` goes silent instead of E0102
#   CO-FG3 every readable hook mixin blinds the class object instead of
#         becoming its edge
#         -> base_singleton_hook_typo_still_accuses must fail
#   CO-FG4 the hook stops matching its keyword (`included` runs on
#         `prepend` too)
#         -> base_singleton_hook_wrong_keyword_still_accuses must fail
#   CO-FG5 the class-object lookup ignores an unreadable hook install
#         -> base_singleton_hook_unreadable_blinds_only_the_class_object
#            must fail: `FguCreate.fgu_level` is a false E0101
#   CO-FG6 a `class << base` the shallow pass does not reach stops
#         counting as unreadable
#         -> base_singleton_hook_unreadable_blinds_only_the_class_object
#            must fail on `FguGate.fgu_gate`
#   CO-FG7 an unreadable install opens the whole class, both tracks
#         -> base_singleton_hook_unreadable_blinds_only_the_class_object
#            must fail: the instance-track `fgu_absent` goes silent
#   CO-FG8 a hook that rebinds `base` is read as if it had not
#         -> base_singleton_hook_rebound_base_stays_silent must fail: the
#            mixin's signature judges `FgrCreate.fgr_call` a false E0102
#   CO-FG9 a parent's self-send stops seeing its subclass's unreadable
#         class object
#         -> base_singleton_hook_unreadable_blinds_only_the_class_object
#            must fail on `FguParent`'s `fgu_level`
#   CO-FG10 a hook that can rebind `base` records nothing (review of #27)
#         -> base_singleton_hook_conditional_rebound_stays_silent must
#            fail: the rebind does not run, `FgcCreate.fgc_call` is a
#            false E0101
#   CO-FG11 a hook parameter list other than `(base)` records nothing
#         (review of #27)
#         -> base_singleton_hook_param_shape_stays_silent must fail:
#            `FgpCreate.fgp_call` is a false E0101
#   CO-FH1 a bare reopening through a proven alias (issue #6, FP-H:
#          `Helper = Core::Helper; module Helper`) is opened instead of
#          becoming its target
#          -> const_alias_reopen_typo_still_accuses must fail: the
#             target's misspelled `fh_tset?` goes silent
#   CO-FH2 the alias-reopening pass never runs
#          -> const_alias_reopen_resolves_to_the_target must fail: main's
#             E0101 on `fh_test?` for the empty `FhApp::Helper`
#   CO-FH3 the reopening's constant writes stay off the target
#          -> const_alias_reopen_resolves_to_the_target must fail on
#             `Helper::FH_LIMIT`
#   CO-FH4 a reopening that cannot become its target is left closed
#          -> const_alias_reopen_unproven_target_stays_open must fail:
#             `Helper.pid` on the empty `FhuApp::Helper`
#   CO-FH5 a reopening with its own methods or mixin edges counts as bare
#          -> const_alias_reopen_with_surface_stays_open must fail on
#             `Method.fhs_method` and `Prepended.fhs_prepended`
#          (a `class << self; prepend M` is also an `extends` edge, so the
#          surface check covers it; a separate singleton-prepend check was
#          BLIND and is not kept)
#   CO-FH6 an open reopening counts as bare
#          -> const_alias_reopen_with_surface_stays_open must fail on
#             `Opened.fhs_opened`
#   CO-FH7 a target that is itself a redirected reopening is not followed
#          -> const_alias_reopen_chain_resolves_to_the_target must fail:
#             `FhcApp::Helper` lands on `FhcMid`'s orphaned empty entry
#   CO-FH8 the write-once proof is dropped
#          -> const_alias_reopen_rewritten_stays_open must fail: the first
#             write (`FhrA::Helper`) is taken as the target of `fhr_b`
#   CO-FH9 a redirect chain that never leaves the reopenings proves a
#          target
#          -> const_alias_reopen_self_resolving_stays_open must fail: the
#             reopening is redirected to itself and stays empty
#   CO-FH10 a reopening with its own surface leaves its target closed
#           (review of #28)
#           -> const_alias_reopen_with_surface_stays_open must fail on
#              `FhsCore::Method.fhs_method`, the surface read through the
#              target's own name
#   CO-FH11 a nested class of the reopening never answers to the target's
#           spelling (review of #28)
#           -> const_alias_reopen_nested_answers_both_spellings must fail:
#              main's E0104 on `FhnCore::Helper::Device`
#   CO-FH12 a nested class split across target and reopening leaves the
#           reopening's entry closed
#           -> const_alias_reopen_nested_collision_stays_open must fail on
#              `FhxApp::Helper::Device.fhx_core`
#   CO-FH13 ... and leaves the target's entry closed
#           -> const_alias_reopen_nested_collision_stays_open must fail on
#              `FhxCore::Helper::Device.fhx_app`
#   CO-FH14 the constant writes of a reopening with its own surface stay
#           off its (opened) target
#           -> const_alias_reopen_with_surface_stays_open must fail: E0104
#              on `FhsCore::Method::FHS_LIMIT`
#   CO-FK1 a dynamic superclass header goes back to raw first-reason-wins
#         (issue #6, FP-K: the body is walked first, so a `raise
#         NotImplementedError` stub's `AbstractRaise` keeps the class
#         passable)
#         -> dynamic_superclass_beats_an_abstract_raise_stub must fail:
#            `< FpkVersionedBase[7.0]` loses `change_column`, E0101 at 21:5
#   CO-FK2 the core-reopening header reason goes back to raw
#         first-reason-wins
#         -> reopened_core_class_beats_an_abstract_raise_stub must fail:
#            `FpkSettings < Hash` loses `fetch`, E0101 at 15:5
#   CO-GR1 the `delayed_job` -> `Delayed` override entry is cut (issue #6)
#         -> delayed_job_locked_from_git_opens_its_namespace must fail
#   CO-GR2 `GIT` sections of the lock go back to unread
#         -> delayed_job_locked_from_git_opens_its_namespace must fail:
#            zammad's `delayed_job` is a `GIT` gem, the entry alone is inert
#   CO-GR3 `PATH` sections are read too
#         -> path_gem_namespace_stays_checked must fail: project code opens
#   CO-GR4 the `net-smtp` -> `Net::SMTP` override entry is cut
#         -> net_smtp_reopen_opens_the_exact_path must fail
#   CO-GR5 the exact-path comparison is cut (top segment only)
#         -> net_smtp_reopen_opens_the_exact_path must fail
#   CO-GR6 `net-smtp` opens the whole `Net` namespace
#         -> net_smtp_never_opens_a_sibling_under_net must fail
#   CO-GR7 the key drops `::`
#         -> underscore_gem_never_opens_a_nested_project_path must fail:
#            `message_bus` pairs with the project's `Message::Bus`
#   CO-FI `Kernel~Pathname` drops out of the inventory (issue #6, FP-I; it
#         was an entry of core.rs's list until the inventory took in 4.0)
#         -> stdlib_pathname_conversion_function_stays_silent must fail
#   CO-FC1 the outside-def pass (issue #6, FP-C, redmine's `def Diff.lcs`)
#         is not run
#         -> outside_def_on_constant_lands_on_its_singleton must fail:
#            `Fpc.lcs` accuses at 13:7 on code MRI runs
#   CO-FC2 its receiver resolves without following literal aliases
#         -> outside_def_on_constant_lands_on_its_singleton must fail:
#            `def FpcAlias.via_alias` files nothing, E0101 at 14:7
#   CO-FC3 its receiver resolves by spelling alone
#         -> outside_def_resolves_in_its_lexical_scope must fail: the
#            top-level `Fpl` answers `only_inner`, `FplHost::Fpl` does not
#   CO-FC4 the walker records the def without its lexical nesting
#         -> outside_def_resolves_in_its_lexical_scope must fail, same way
#   CO-FC5 a second outside def of one name keeps the first one's arity
#         -> outside_def_twice_has_no_provable_arity must fail: E0102 on
#            the two-argument call MRI runs
#   CO-FC6 an outside def keeps its Sorbet sig as a contract
#         -> outside_def_never_carries_a_contract must fail: E0103 on a
#            sig reached only through an alias
#   CO-FC7 an outside def leaves the in-body sig it replaces a contract
#         -> outside_def_redefinition_drops_the_contract must fail: E0103
#            on the String the replacing body takes
#   CO-FC8 only a second OUTSIDE def makes the arity unknown
#         -> outside_def_replacing_an_in_body_def_proves_nothing must fail:
#            E0102 and E0101 from the in-body def MRI replaced
#   CO-FC9 an outside def leaves the `#:` signature it replaces in force
#         -> outside_def_replacing_an_rbs_signed_def_drops_the_signature
#            must fail: E0101 `upcase` on the replaced Fpg
#   CO-FC10 an unresolved receiver falls back to its spelling
#         -> outside_def_on_an_unresolved_receiver_files_nothing must fail:
#            the top-level `Fpu` answers `only_inner`
#   CO-FC11 `def X.method_missing` is filed as one more method
#         -> outside_method_missing_silences_only_the_class_object must
#            fail: `Fqm.anything` accuses on code MRI runs
#   CO-FC12 it opens the whole class instead of the class object
#         -> outside_method_missing_silences_only_the_class_object must
#            fail: `Fqm.new.anything` stops accusing
#   CO-FC13 a parenthesized receiver is not read
#         -> outside_def_reads_a_parenthesized_receiver must fail
#   CO-FC14 a nested pair of parentheses is not read
#         -> outside_def_reads_a_parenthesized_receiver must fail on `two`
#   CO-FC15 a def the walker does not reach (method body, block) is not
#         recorded
#         -> outside_def_in_a_method_body_answers_only_its_name must fail
#   CO-FC16 such a def claims an arity
#         -> outside_def_in_a_block_answers_only_its_name must fail: E0102
#   CO-FC17 a def the walker did reach is recorded twice
#         -> single_outside_def_still_accuses must fail: its arity and
#            return type stop accusing
#   CO-FC18 `X.define_singleton_method(:m)` is not recorded
#         -> outside_define_singleton_method_answers_only_its_name must fail
#   CO-FC19 the unreached def loses its lexical nesting
#         -> outside_def_in_a_method_body_answers_only_its_name must fail:
#            the top-level `Fqi` answers `inner`, `FqiHost::Fqi` does not
#   CO-RA1 a trailing `#:` type on an `attr_*` line is a malformed sig
#         (sorbet-parity probe `rbs_attr`)
#         -> trailing_attr_type_is_silent must fail: E0105
#   CO-RA2 any trailing comment on an `attr_*` line is accepted
#         -> malformed_attr_type_and_bare_type_above_a_def_still_warn must
#            fail: `#: Array[` goes silent
#   CO-RA3 a trailing method type on an `attr_*` line signs the next def
#         -> trailing_attr_method_type_never_signs_the_next_def must fail
#   CO-RA4 a bare type counts as an attribute's anywhere
#         -> malformed_attr_type_and_bare_type_above_a_def_still_warn must
#            fail: `#: Integer` above a `def` goes silent
#   CO-RA5 a dangling `Process::` is an attribute type
#         -> malformed_attr_type_and_bare_type_above_a_def_still_warn must
#            fail
#   CO-PD1 the body of a `def` passed to a class-body call is not checked
#         -> def_behind_a_visibility_macro_is_checked_on_its_own_track must
#            fail
#   CO-PD2 a macro that may replace the method lends its body the
#         signature filed under the name
#         -> def_behind_an_unknown_macro_proves_no_arity_or_type must fail:
#            E0101 `upcase` on the later def's Integer
#   CO-PD3 `private_class_method def self.x` is checked as an instance
#         -> def_behind_a_visibility_macro_is_checked_on_its_own_track must
#            fail
#   CO-PD4 a `def` two calls deep is not checked
#         -> def_behind_an_unknown_macro_is_checked must fail
#   CO-PD5 a filed `def` is not found behind its macro
#         -> def_behind_a_visibility_macro_keeps_its_return_type must fail
#   CO-PD6 a value under `||=`/`&&=` is taken to always run
#         -> index_write_value_may_not_run must fail
#   CO-PD7 the receiver of an index write is not checked
#         -> index_write_is_checked must fail at 19:7
#   CO-PD8 its arguments are not checked
#         -> index_write_is_checked must fail at 24:9
#   CO-PD9 a `def` passed to any other call is not filed
#         -> def_behind_an_unknown_macro_proves_no_arity_or_type must fail:
#            the closed class does not answer it, E0101
#   CO-PD10 it is filed with its written arity
#         -> same test must fail: E0102 on the replacement's call
#   CO-PD11 it is filed with its written signature
#         -> same test must fail: E0101 on the replacement's String
#   CO-PD12 `memoize def X.m` keeps its written arity
#         -> same test must fail: E0102 on `uvc_out(1, 2)`
#   CO-PD13 `private memoize def x` is not filed
#         -> definitions_and_writes_behind_a_prefix_are_seen must fail
#   CO-PD14 `private attr_reader :x` is not filed
#         -> definitions_and_writes_behind_a_prefix_are_seen must fail
#   CO-PD15 a visibility macro counts as one that may replace the method
#         -> def_behind_a_visibility_macro_keeps_its_return_type must fail
#   CO-PD16 `def X.m` is checked on the class it is written in
#         -> def_on_another_object_has_an_unknown_self must fail
#   CO-PD17 a local written only by a skipped `||=` value is taken as set
#         -> index_write_value_may_not_run must fail: E0101 `to_a`
#
# CO-R's former emission-blocker mutation was BLIND: Widget's unknown
# class-body call sets `open`, so lookup_singleton returns Inconclusive
# before the NotFound emission arm. The second ancestry walk there added
# no protection. It is removed; CO-R now mutates the effective guard.
# This is not a census-only probe: the named test checks diagnostics
# before labels, and must fail because the mutant emits a false E0101.
#
# Builds/tests go to $ROOT/target: measuring what another target-dir
# produced is the 2026-09-17 stale-binary defect (AGENTS.md), and on a
# machine with a global `build.target-dir` two worktrees otherwise
# resolve each other's rmeta (2026-09-17).
set -uo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
IDX=crates/itaruby_semantic/src/index.rs
DIS=crates/itaruby_semantic/src/discovery.rs
CHK=crates/itaruby_semantic/src/check.rs
COR=crates/itaruby_semantic/src/core.rs
RBS=crates/itaruby_semantic/src/rbs_comment.rs
INV=crates/itaruby_semantic/declarations/core_inventory.txt
BAK_IDX=$ROOT/target/flip-index.rs.orig
BAK_DIS=$ROOT/target/flip-discovery.rs.orig
BAK_CHK=$ROOT/target/flip-check.rs.orig
BAK_COR=$ROOT/target/flip-core.rs.orig
BAK_RBS=$ROOT/target/flip-rbs_comment.rs.orig
BAK_INV=$ROOT/target/flip-core_inventory.txt.orig
LOG=$ROOT/target/class-object-flip-mutants-test.txt

fail=0
ok()  { printf 'PASS %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fail=1; }

mkdir -p "$ROOT/target"
cp "$IDX" "$BAK_IDX"
cp "$DIS" "$BAK_DIS"
cp "$CHK" "$BAK_CHK"
cp "$COR" "$BAK_COR"
cp "$RBS" "$BAK_RBS"
cp "$INV" "$BAK_INV"
cmp -s "$INV" "$BAK_INV" || { echo "ABORT: backup of $INV failed; nothing was mutated"; exit 1; }
restore() {
  cp "$BAK_IDX" "$IDX"
  cp "$BAK_DIS" "$DIS"
  cp "$BAK_CHK" "$CHK"
  cp "$BAK_COR" "$COR"
  cp "$BAK_RBS" "$RBS"
  cp "$BAK_INV" "$INV"
}
trap restore EXIT

# One test-binary run over every suite these mutants can be accused by.
compiles=0
failing=
# Sets `compiles` and `failing` in the CALLER's shell — never called in a
# command substitution, because a subshell's assignments die with it and
# "did not compile" would read as "green".
run_suite() {
  # `--no-fail-fast` is load-bearing, not hygiene: cargo stops after the
  # first failing test BINARY, so without it a mutant whose control lives
  # in a later suite reports "expected X to fail" while X never ran.
  CARGO_TARGET_DIR="$ROOT/target" cargo test -p itaruby_semantic --no-fail-fast \
    --test singleton_track --test singleton_lookup --test dark_singleton \
    --test extended_hook --test rebindable_guard --test gem_reopen_lockfile \
    --test gem_kernel_dsl --test abstract_raise --test module_include_tsig \
    --test rdoc_directives --test unvisited_code --test open_class_arity >"$LOG" 2>&1
  if grep -q 'could not compile' "$LOG"; then compiles=0; else compiles=1; fi
  failing=$(grep -oE '^test [a-z0-9_]+ \.\.\. FAILED' "$LOG" | awk '{print $2}' | sort -u)
}

# `sed` cannot express these anchors: several span lines and all of them
# must match EXACTLY once. A miss prints INVALIDO and fails the script
# rather than silently mutating nothing — a mutant that was never
# injected is not a passing mutant.
inject() {
  NEEDLE=$2 REPL=$3 python3 - "$1" <<'PY'
import os, sys
path = sys.argv[1]
src = open(path).read()
needle, repl = os.environ['NEEDLE'], os.environ['REPL']
n = src.count(needle)
if n != 1:
    print(f'INVALIDO: anchor matched {n} times in {path}', file=sys.stderr)
    sys.exit(2)
open(path, 'w').write(src.replace(needle, repl))
PY
}

# mutant <label> <file> <needle> <replacement> <must-fail test> <rationale>
mutant() {
  local label=$1 file=$2 needle=$3 repl=$4 expect=$5 why=$6
  printf '\n--- %s: %s\n' "$label" "$why"
  restore
  if ! inject "$file" "$needle" "$repl"; then
    bad "$label INVALIDO — anchor not found, mutant never injected"
    restore
    return
  fi
  run_suite
  if (( ! compiles )); then
    bad "$label did not compile — a mutant that cannot run proves nothing"
  elif [[ -z $failing ]]; then
    bad "$label BLIND — compiles and the suite is green: the control is missing, not the change safe"
  elif grep -qx "$expect" <<<"$failing"; then
    ok "$label accused by $expect ($(tr '\n' ' ' <<<"$failing" | sed 's/ $//'))"
  else
    bad "$label expected $expect to fail, got: $(tr '\n' ' ' <<<"$failing")"
  fi
  restore
  cmp -s "$IDX" "$BAK_IDX" && cmp -s "$DIS" "$BAK_DIS" \
    && cmp -s "$CHK" "$BAK_CHK" && cmp -s "$COR" "$BAK_COR" \
    && cmp -s "$RBS" "$BAK_RBS" && cmp -s "$INV" "$BAK_INV" \
    || bad "$label source NOT restored byte-identical"
}

echo '--- baseline (shipped source)'
run_suite
if (( ! compiles )); then echo 'ABORT: shipped source does not compile'; exit 1; fi
if [[ -n $failing ]]; then
  echo "ABORT: baseline is not green — failing: $(tr '\n' ' ' <<<"$failing")"
  exit 1
fi
ok 'baseline green (every accusing fixture fires, every silent fixture quiet)'

mutant CO-A "$IDX" \
  '            let (chain, complete) = self.ancestors(mid);
            for &a in &chain {
                let m = self.class(a);
                if m.open {
                    return Some(MethodLookup::Inconclusive);
                }
                if let Some(sig) = m.methods.get(name) {
                    return Some(MethodLookup::Found(sig, a));
                }
            }
            if !complete {
                return Some(MethodLookup::Inconclusive);
            }' \
  '            if let Some(sig) = self.class(mid).methods.get(name) {
                return Some(MethodLookup::Found(sig, mid));
            }' \
  extend_module_include_resolves_transitively \
  'the extend consult stops walking the extended module own ancestry'

mutant CO-B "$IDX" \
  '                if m.open {
                    return Some(MethodLookup::Inconclusive);
                }
                if let Some(sig) = m.methods.get(name) {' \
  '                if let Some(sig) = m.methods.get(name) {' \
  extend_open_module_never_accuses \
  'an OPEN ancestor of the extended module stops making the surface unreadable'

mutant CO-C "$IDX" \
  '            &["Module", "Object", "Kernel", "BasicObject"]
        } else {
            &["Class", "Module", "Object", "Kernel", "BasicObject"]
        };' \
  '            &["Module", "Class"]
        } else {
            &["Class"]
        };' \
  core_ext_object_reopening_resolves_on_the_class_object_track \
  'the class-object chain stops at Class/Module: Object/Kernel reopenings go unread'

mutant CO-D "$IDX" \
  '        if matches!(name, "instance" | "_load" | "clone") && self.includes_singleton_mixin(id) {
            return true;
        }' \
  '' \
  singleton_mixin_instance_never_accuses \
  'the include-Singleton softening is cut'

mutant CO-E "$IDX" \
  'matches!(name, "instance" | "_load" | "clone") && self.includes_singleton_mixin(id)' \
  'self.includes_singleton_mixin(id)' \
  singleton_mixin_typo_accuses_after_the_flip \
  'the Singleton softening loses its NAME gate and swallows the typo too'

mutant CO-F "$IDX" \
  '                            self.harvest_block_nested_definitions(scope, nesting, &block);' \
  '' \
  block_nested_class_registers_at_its_lexical_path \
  'block-nested class/module definitions stop being registered'

mutant CO-G "$IDX" \
  '            frag.open = true;
            frag.open_reason = Some(OpenReason::BlockNestedDefinition);' \
  '' \
  block_nested_class_registers_at_its_lexical_path \
  'the registered fragment is born CLOSED: a body nobody read becomes a surface'

mutant CO-H "$IDX" \
  '            "define_singleton_method" => self.harvest_hook_define(i, call, true),' \
  '' \
  define_singleton_method_hook_lands_on_the_extenders_class_object \
  'the singleton spelling of a hook install stops being filed'

mutant CO-I "$IDX" \
  '        if count_local_reads(&body, &pname) > consumed {
            self.fragments[i].hook_installs_opaque = true;
        }' \
  '' \
  hook_base_escaping_into_a_block_opens_the_extender \
  'the hook base-escape opacity check is cut: nested-block installs read as absent'

mutant CO-J "$IDX" \
  '        b"eval" => (!args.is_empty()).then_some(OpenReason::EvalOrSend),' \
  '' \
  def_body_eval_opens_the_enclosing_class \
  'a bare eval in a method body stops opening its class'

mutant CO-K "$CHK" \
  '            Node::SelfNode { .. } if self.rebindable_block_depth > 0 => Ty::Unknown,
' \
  '' \
  self_receiver_in_a_rebindable_block_is_never_accused \
  'explicit self in a rebindable block is typed as the lexical class, and blamed on it'

mutant CO-L "$DIS" \
  '        "queue_classic" => Some("QC"),' \
  '' \
  queue_classic_reopen_needs_the_exception_table_and_stays_silent \
  'the queue_classic -> QC override entry is cut'

mutant CO-M "$COR" \
  'const GEM_KERNEL_METHODS: &[&str] = &["Stoplight", "Rainbow", "_", "s_", "BigDecimal"];' \
  'const GEM_KERNEL_METHODS: &[&str] = &["Stoplight", "Rainbow", "_", "s_"];' \
  bundled_gem_kernel_conversion_function_stays_silent \
  'BigDecimal drops out of the bundled-gem Kernel table'

mutant CO-N "$IDX" \
  '                                    "include" | "prepend" if in_singleton => {
                                        self.singleton_mixin(i, call.name().as_slice(), path);
                                    }' \
  '' \
  sclass_include_arity_is_checked \
  'an include inside class << self goes back to the INSTANCE track'

mutant CO-O "$IDX" \
  '        if !class.methods.is_empty() || !class.singleton_methods.is_empty() {
            continue;
        }' \
  '' \
  string_source_definition_never_opens_a_real_class \
  'the string-source pass loses its bare-stub gate and blinds real classes'

mutant CO-P "$IDX" \
  '    apply_string_source_definitions(&mut index);' \
  '' \
  string_source_definition_opens_a_bare_stub \
  'the string-source pass never runs'

mutant CO-Q "$CHK" \
  '                        self.emit_with(
                            msg_loc.0,
                            msg_loc.1,
                            E0101_UNKNOWN_METHOD,
                            Severity::Error,
                            message,
                            suggestion,
                        );
                        Ty::Unknown' \
  '                        let _ = (message, suggestion);
                        Ty::Unknown' \
  extend_typo_accuses_on_the_class_object_track \
  'THE FLIP: the class-object E0101 emission is cut'

mutant CO-R "$IDX" \
  '            if class.open || class.singleton_unreadable {
                return MethodLookup::Inconclusive;
            }
            if let Some(m) = class.singleton_methods.get(name) {' \
  '            if class.singleton_unreadable {
                return MethodLookup::Inconclusive;
            }
            if let Some(m) = class.singleton_methods.get(name) {' \
  unrecognized_class_body_call_keeps_the_receiver_open \
  'THE LOOKUP GATE: an open singleton ancestor is treated as closed and emits E0101'

mutant CO-S "$IDX" \
  '    apply_namespace_only_modules(&mut index);' \
  '' \
  namespace_only_module_stays_open \
  'the namespace-only pass never runs: a reopened gem module reads as closed and empty'

mutant CO-T "$IDX" \
  '        if let Some(at) = path.find("::") {
            namespaces.insert(&path[..at]);
        }' \
  '        let mut end = 0;
        while let Some(at) = path[end..].find("::") {
            end += at;
            namespaces.insert(&path[..end]);
            end += 2;
        }' \
  nested_namespace_module_still_accuses \
  'the namespace-only pass collects every proper prefix, not only the first segment: a nested project namespace stops accusing'

mutant CO-U "$IDX" \
  '        if let Some(at) = path.find("::") {
            namespaces.insert(&path[..at]);
        }' \
  '        namespaces.insert(&path[..path.find("::").unwrap_or(path.len())]);' \
  constants_only_module_still_accuses \
  'the namespace-only pass takes every top-level path, nested or not: a constant holder reads as a namespace'

mutant CO-V "$IDX" \
  '            class.is_module && !carries_own_surface(class)' \
  '            !carries_own_surface(class)' \
  namespace_only_class_still_accuses \
  'the namespace-only pass loses its module check: a class holding only nested definitions stops accusing'

mutant CO-W1 "$IDX" \
  '    !class.methods.is_empty()
        || !class.singleton_methods.is_empty()' \
  '    !class.singleton_methods.is_empty()' \
  namespace_module_with_own_methods_still_accuses \
  'the surface check stops counting instance methods: Vaultbox reads as namespace-only'

mutant CO-W2 "$IDX" \
  '        || !class.singleton_methods.is_empty()
        || !class.includes.is_empty()' \
  '        || !class.includes.is_empty()' \
  namespace_module_with_own_methods_still_accuses \
  'the surface check stops counting module methods: Ledgerline reads as namespace-only'

mutant CO-W3 "$IDX" \
  '        || !class.includes.is_empty()
        || !class.prepends.is_empty()' \
  '        || !class.prepends.is_empty()' \
  namespace_module_with_mixins_still_accuses \
  'the surface check stops counting include edges: Kitbag reads as namespace-only'

mutant CO-W4 "$IDX" \
  '        || !class.prepends.is_empty()
        || !class.extends.is_empty()' \
  '        || !class.extends.is_empty()' \
  namespace_module_with_mixins_still_accuses \
  'the surface check stops counting prepend edges: Gearbox reads as namespace-only'

mutant CO-W5 "$IDX" \
  '        || !class.prepends.is_empty()
        || !class.extends.is_empty()
}' \
  '        || !class.prepends.is_empty()
}' \
  namespace_module_with_mixins_still_accuses \
  'the surface check stops counting extend edges: Toolkit reads as namespace-only'

mutant CO-X1 "$IDX" \
  '        let mixins = if prepend { &core.prepends } else { &core.includes };' \
  '        let mixins = if prepend { &core.prepends } else { return None };' \
  core_reopening_mixin_resolves_on_the_class_object_track \
  'the core-reopening consult stops reading its includes: class Module; include T::Sig puts nothing on class objects'

mutant CO-X2 "$IDX" \
  '        let mixins = if prepend { &core.prepends } else { &core.includes };' \
  '        let mixins = if prepend { return None } else { &core.includes };' \
  core_reopening_mixin_resolves_on_the_class_object_track \
  'the core-reopening consult stops reading its prepends'

mutant CO-X3 "$IDX" \
  '            let Some(mid) = self.resolve_const(&core.nesting, mixin) else {
                continue;
            };
            for a in self.ancestors(mid).0 {' \
  '            let Some(mid) = self.resolve_const(&core.nesting, mixin) else {
                return Some(MethodLookup::Inconclusive);
            };
            for a in self.ancestors(mid).0 {
                if self.class(a).open {
                    return Some(MethodLookup::Inconclusive);
                }' \
  core_reopening_open_mixin_never_blinds_the_class_object_track \
  'the core-reopening consult goes fail-closed: one open mixin of Object silences every class object'

mutant CO-X4 "$IDX" \
  '            for a in self.ancestors(mid).0 {
                if let Some(m) = self.class(a).methods.get(name) {' \
  '            for a in self.ancestors(mid).0 {
                if self.class(a).open {
                    continue;
                }
                if let Some(m) = self.class(a).methods.get(name) {' \
  core_reopening_open_mixin_never_blinds_the_class_object_track \
  'the core-reopening consult skips an open mixin: the literal def of a declared-open T::Sig goes unread'

mutant CO-X5 "$IDX" \
  '            for a in self.ancestors(mid).0 {
                if let Some(m) = self.class(a).methods.get(name) {' \
  '            for a in self.ancestors(mid).0 {
                if let Some(m) = self.class(a).methods.values().next() {' \
  core_reopening_mixin_typo_still_accuses \
  'the core-reopening consult loses its name key: a misspelling resolves to the mixin method'

mutant CO-X6 "$IDX" \
  '        (name == "sig" && self.ancestors(module).0.contains(&t_sig)).then_some(MethodLookup::Inconclusive)' \
  '        self.ancestors(module).0.contains(&t_sig).then_some(MethodLookup::Inconclusive)' \
  core_reopening_tsig_typo_still_accuses \
  'the declared T::Sig answer loses its name key: a misspelled class-object call goes silent'

mutant CO-X7 "$IDX" \
  '            if let Some(answer) = self.sorbet_sig_mixin_answer(mid, name) {
                return Some(answer);
            }' \
  '' \
  core_reopening_tsig_answers_sig_without_vendored_runtime \
  'the core-reopening consult stops answering sig behind T::Sig: class Module; include T::Sig leaves sig E0101'

mutant CO-Y1 "$IDX" \
  '            if let Some(found) = self.core_chain_definition(&["Object", "Kernel", "BasicObject"], name) {
                return found;
            }' \
  '' \
  project_kernel_reopening_resolves_on_the_instance_track \
  'the instance track stops reading project Kernel/Object reopenings: zammad'"'"'s receiverless __ is E0101 again'

mutant CO-Y2 "$IDX" \
  '        self.class(cid).methods.get(name).map(|m| MethodLookup::Found(m, cid))' \
  '        self.class(cid).methods.values().next().map(|m| MethodLookup::Found(m, cid))' \
  project_kernel_reopening_undefined_name_still_accuses \
  'the core-chain consult loses its name key: a name the Kernel reopening does not define resolves to its one method'

mutant CO-Z1 "$IDX" \
  '            if call.prepend != prepend || call.receiver.trim_start_matches("::") != link {' \
  '            if call.prepend != prepend || call.prepend || call.receiver.trim_start_matches("::") != link {' \
  core_call_mixin_resolves_on_the_class_object_track \
  'the call-form consult stops reading prepends: Module.prepend(M) puts nothing on class objects'

mutant CO-Z2 "$IDX" \
  '            if call.prepend != prepend || call.receiver.trim_start_matches("::") != link {' \
  '            if call.prepend != prepend || !call.prepend || call.receiver.trim_start_matches("::") != link {' \
  core_call_mixin_resolves_on_the_class_object_track \
  'the call-form consult stops reading includes'

mutant CO-Z3 "$IDX" \
  '            b"send" | b"public_send" | b"__send__" => None,
            _ => return,
        };
        let Some(receiver) = node.receiver().as_ref().and_then(const_path_str) else { return };' \
  '            _ => return,
        };
        let Some(receiver) = node.receiver().as_ref().and_then(const_path_str) else { return };' \
  core_call_mixin_resolves_on_the_class_object_track \
  'the collector loses its send(:prepend, M) unwrap'

mutant CO-Z4 "$IDX" \
  '                .find_map(|a| self.class(a).methods.get(name).map(|m| MethodLookup::Found(m, a)))
                .or_else(|| self.sorbet_sig_mixin_answer(module, name))
        })' \
  '                .find_map(|a| self.class(a).methods.values().next().map(|m| MethodLookup::Found(m, a)))
                .or_else(|| self.sorbet_sig_mixin_answer(module, name))
        })' \
  core_call_mixin_typo_still_accuses \
  'the call-form consult loses its name key: a misspelling resolves to the mixin method'

mutant CO-Z9 "$IDX" \
  '                .or_else(|| self.sorbet_sig_mixin_answer(module, name))' \
  '' \
  core_call_tsig_answers_sig_without_vendored_runtime \
  'the call-form consult stops answering sig behind T::Sig: Module.include(T::Sig) leaves sig E0101'

mutant CO-Z5 "$IDX" \
  '            b"include" => Some(false),
            b"prepend" => Some(true),' \
  '            b"include" | b"extend" => Some(false),
            b"prepend" => Some(true),' \
  core_call_extend_still_accuses \
  'the collector records Module.extend(M): Module own singleton read as every class object dispatch'

mutant CO-Z6 "$IDX" \
  '            if self.resolve_const(&call.nesting, &call.receiver).is_some_and(|id| self.class(id).path != link) {
                return None;
            }' \
  '' \
  core_call_mixin_shadowed_receiver_still_accuses \
  'the call-form consult ignores what the receiver resolves to: a namespace-shadowed Module reads as the core link'

mutant CO-Z7 "$IDX" \
  '            if call.prepend != prepend || call.receiver.trim_start_matches("::") != link {' \
  '            if call.prepend != prepend {' \
  core_call_class_mixin_skips_module_objects \
  'the call-form consult stops matching the record link: Class.include(M) reaches module objects'

mutant CO-Z8 "$IDX" \
  '        if !answers.all(|other| same(&other)) {
            return Some(MethodLookup::Inconclusive);
        }' \
  '' \
  core_call_mixin_order_unproven_stays_silent \
  'a link tier picks the call form over a later keyword prepend: two competing cco_size definitions read as the narrow one'

mutant CO-FG1 "$IDX" \
  '                        if name == "included" || name == "prepended" {
                            self.harvest_base_singleton(i, &def, name == "prepended");' \
  '                        if name == "included" {
                            self.harvest_base_singleton(i, &def, name == "prepended");' \
  base_singleton_hook_resolves_on_the_class_object_track \
  'the walker stops reading the prepended hook: spree'"'"'s Callable never reaches the prepender'"'"'s class object'

mutant CO-FG2 "$IDX" \
  '        b"include" => false,
        b"prepend" => true,
        _ => return None,' \
  '        b"prepend" => true,
        _ => return None,' \
  base_singleton_hook_include_arity_is_checked \
  'class << base; include M stops being an edge: its signature is no longer checked'

mutant CO-FG3 "$IDX" \
  '        let Some((prepend, module)) = edge else {
            index.classes[i].singleton_unreadable = true;
            continue;
        };' \
  '        let Some((prepend, module)) = edge else {
            index.classes[i].singleton_unreadable = true;
            continue;
        };
        index.classes[i].singleton_unreadable = true;' \
  base_singleton_hook_typo_still_accuses \
  'a readable hook mixin blinds the class object: the misspelling goes silent'

mutant CO-FG4 "$IDX" \
  '.hook_base_singleton.iter().filter(|h| h.on_prepend == on_prepend)' \
  '.hook_base_singleton.iter().filter(|h| h.on_prepend == on_prepend || !h.on_prepend)' \
  base_singleton_hook_wrong_keyword_still_accuses \
  'the included hook is read on prepend: its mixin lands where Ruby never runs it'

mutant CO-FG5 "$IDX" \
  '            if class.open || class.singleton_unreadable {' \
  '            if class.open {' \
  base_singleton_hook_unreadable_blinds_only_the_class_object \
  'the class-object lookup ignores an unreadable hook install: attr_accessor in class << base is a false E0101'

mutant CO-FG6 "$IDX" \
  '        if count_base_singleton_classes(&body, Some(pname)) > read {' \
  '        if count_base_singleton_classes(&body, Some(pname)) > read + 1 {' \
  base_singleton_hook_unreadable_blinds_only_the_class_object \
  'a class << base inside a conditional reads as absent: fgu_gate is a false E0101'

mutant CO-FG7 "$IDX" \
  '            index.classes[i].singleton_unreadable = true;
            continue;' \
  '            index.classes[i].open = true;
            continue;' \
  base_singleton_hook_unreadable_blinds_only_the_class_object \
  'an unreadable install opens both tracks: the instance-track fgu_absent goes silent'

mutant CO-FG8 "$IDX" \
  '        let Some(pname) = param.as_deref().filter(|p| !local_rebound(&body, p)) else {' \
  '        let Some(pname) = param.as_deref() else {' \
  base_singleton_hook_rebound_base_stays_silent \
  'a rebound base is read as the mixer: FgrCallable is credited to the prepender'

mutant CO-FG10 "$IDX" \
  '            if count_base_singleton_classes(&body, param.as_deref()) > 0 {' \
  '            if param.is_none() && count_base_singleton_classes(&body, param.as_deref()) > 0 {' \
  base_singleton_hook_conditional_rebound_stays_silent \
  'a hook that can rebind base records nothing: a rebind that does not run leaves a false E0101'

mutant CO-FG11 "$IDX" \
  '            if count_base_singleton_classes(&body, param.as_deref()) > 0 {' \
  '            if param.is_some() && count_base_singleton_classes(&body, param.as_deref()) > 0 {' \
  base_singleton_hook_param_shape_stays_silent \
  'a hook parameter list other than (base) records nothing: its class << base mixin is a false E0101'

mutant CO-FG9 "$IDX" \
  '                if class.open || (singleton && class.singleton_unreadable) || map.contains_key(name) {' \
  '                if class.open || map.contains_key(name) {' \
  base_singleton_hook_unreadable_blinds_only_the_class_object \
  'a parent self-send ignores its unreadable subclass: FguParent'"'"'s fgu_level is a false E0101'

mutant CO-FH1 "$IDX" \
  '            index.by_path.insert(alias, real);' \
  '            merge_open(index, reopen, OpenReason::AliasReopening);' \
  const_alias_reopen_typo_still_accuses \
  'a bare reopening through a proven alias is opened instead of becoming its target: the target misspelling goes silent'

mutant CO-FH2 "$IDX" \
  '    apply_alias_reopenings(&mut index);
' \
  '' \
  const_alias_reopen_resolves_to_the_target \
  'the alias-reopening pass never runs: Helper is the empty FhApp::Helper again'

mutant CO-FH3 "$IDX" \
  '            index.classes[real.0 as usize].consts.extend(consts);' \
  '            let _ = consts;' \
  const_alias_reopen_resolves_to_the_target \
  'the reopening constant writes stay off the target: Helper::FH_LIMIT is unresolved'

mutant CO-FH4 "$IDX" \
  '            merge_open(index, reopen, OpenReason::AliasReopening);
            continue;' \
  '            continue;' \
  const_alias_reopen_unproven_target_stays_open \
  'a reopening that cannot become its target is left closed and empty'

mutant CO-FH5 "$IDX" \
  '        !carries_own_surface(class) && !class.open' \
  '        !class.open' \
  const_alias_reopen_with_surface_stays_open \
  'a reopening with its own methods or mixin edges counts as bare: the target never holds them'

mutant CO-FH6 "$IDX" \
  '        !carries_own_surface(class) && !class.open' \
  '        !carries_own_surface(class)' \
  const_alias_reopen_with_surface_stays_open \
  'an open reopening counts as bare: what its body adds dynamically is lost'

mutant CO-FH7 "$IDX" \
  '        let Some(real) = real.and_then(|real| follow_redirects(&redirects, real)) else {' \
  '        let Some(real) = real else {' \
  const_alias_reopen_chain_resolves_to_the_target \
  'a target that is itself a redirected reopening is not followed: the alias lands on an orphaned empty entry'

mutant CO-FH8 "$IDX" \
  '            .filter(|_| alias_written_once(index, alias));' \
  '            ;' \
  const_alias_reopen_rewritten_stays_open \
  'the write-once proof is dropped: the first of two writes is taken as the target'

mutant CO-FH9 "$IDX" \
  '            None => return Some(real),
        }
    }
    None' \
  '            None => return Some(real),
        }
    }
    Some(real)' \
  const_alias_reopen_self_resolving_stays_open \
  'a redirect chain that never leaves the reopenings proves a target: the reopening is redirected to itself'

mutant CO-FH10 "$IDX" \
  '            merge_open(index, real, OpenReason::AliasReopening);
' \
  '' \
  const_alias_reopen_with_surface_stays_open \
  'a reopening with its own surface leaves its target closed: the surface read through the target name is accused'

mutant CO-FH11 "$IDX" \
  '        answer_target_spelling(index, &alias, real);
' \
  '' \
  const_alias_reopen_nested_answers_both_spellings \
  'a nested class of the reopening never answers to the target spelling: FhnCore::Helper::Device is unresolved'

mutant CO-FH12 "$IDX" \
  '                merge_open(index, id, OpenReason::AliasReopening);
' \
  '' \
  const_alias_reopen_nested_collision_stays_open \
  'a nested class split across target and reopening leaves the reopening entry closed'

mutant CO-FH13 "$IDX" \
  '                merge_open(index, other, OpenReason::AliasReopening);
' \
  '' \
  const_alias_reopen_nested_collision_stays_open \
  'a nested class split across target and reopening leaves the target entry closed'

mutant CO-FH14 "$IDX" \
  '            index.classes[real.0 as usize].consts.extend(shared);' \
  '            let _ = shared;' \
  const_alias_reopen_with_surface_stays_open \
  'the constant writes of a reopening with its own surface stay off its target: FHS_LIMIT is unresolved'

mutant CO-FK1 "$IDX" \
  '                                self.open_class(fi, OpenReason::DynamicSuperclass);' \
  '                                let f = &mut self.fragments[fi];
                                f.open = true;
                                f.body_unreadable = true;
                                if f.open_reason.is_none() {
                                    f.open_reason = Some(OpenReason::DynamicSuperclass);
                                }' \
  dynamic_superclass_beats_an_abstract_raise_stub \
  'a call superclass stops replacing an earlier AbstractRaise: the migration reads as a closed base with no superclass'

mutant CO-FK2 "$IDX" \
  '                            if open_reason_replaces(f.open_reason, OpenReason::ReopenedExternal) {' \
  '                            if f.open_reason.is_none() {' \
  reopened_core_class_beats_an_abstract_raise_stub \
  'a core reopening stops replacing an earlier AbstractRaise: the reopened Hash reads as a closed class'

mutant CO-GR1 "$DIS" \
  '        "delayed_job" => Some("Delayed"),' \
  '' \
  delayed_job_locked_from_git_opens_its_namespace \
  'the delayed_job -> Delayed override entry is cut'

mutant CO-GR2 "$DIS" \
  '            in_gem_specs = matches!(line, "GEM" | "GIT");' \
  '            in_gem_specs = line == "GEM";' \
  delayed_job_locked_from_git_opens_its_namespace \
  'GIT sections go unread: the delayed_job entry is inert on a forked gem'

mutant CO-GR3 "$DIS" \
  '            in_gem_specs = matches!(line, "GEM" | "GIT");' \
  '            in_gem_specs = matches!(line, "GEM" | "GIT" | "PATH");' \
  path_gem_namespace_stays_checked \
  'PATH sections are read: project code under a path gem opens'

mutant CO-GR4 "$DIS" \
  '        "net-smtp" => Some("Net::SMTP"),' \
  '' \
  net_smtp_reopen_opens_the_exact_path \
  'the net-smtp -> Net::SMTP override entry is cut'

mutant CO-GR5 "$IDX" \
  '            namespaces.contains(top) || namespaces.contains(&key)' \
  '            namespaces.contains(top)' \
  net_smtp_reopen_opens_the_exact_path \
  'the exact-path comparison is cut: a two-segment entry never matches'

mutant CO-GR6 "$DIS" \
  '        "net-smtp" => Some("Net::SMTP"),' \
  '        "net-smtp" => Some("Net"),' \
  net_smtp_never_opens_a_sibling_under_net \
  'net-smtp opens every class the project keeps under Net'

mutant CO-GR7 "$DIS" \
  "        if c.is_ascii_alphanumeric() || c == ':' {" \
  '        if c.is_ascii_alphanumeric() {' \
  underscore_gem_never_opens_a_nested_project_path \
  'the key drops ::, so message_bus pairs with Message::Bus'

mutant CO-FI "$INV" \
  'Kernel~Pathname
' \
  '' \
  stdlib_pathname_conversion_function_stays_silent \
  'Pathname drops out of the inventory of Kernel private methods'

mutant CO-FC1 "$IDX" \
  '    apply_outside_singleton_defs(&mut index);' \
  '' \
  outside_def_on_constant_lands_on_its_singleton \
  'the outside-def pass never runs: def Fpc.lcs files nothing'

mutant CO-FC2 "$IDX" \
  '        let Some(id) = index.resolve_const_through_aliases(&nesting, &target) else { continue };' \
  '        let Some(id) = index.resolve_const(&nesting, &target) else { continue };' \
  outside_def_on_constant_lands_on_its_singleton \
  'the receiver stops following literal aliases: def FpcAlias.via_alias files nothing'

mutant CO-FC3 "$IDX" \
  '        let Some(id) = index.resolve_const_through_aliases(&nesting, &target) else { continue };' \
  '        let Some(id) = index.by_path.get(target.trim_start_matches("::")).copied() else { continue };' \
  outside_def_resolves_in_its_lexical_scope \
  'the receiver resolves by spelling alone: the top-level Fpl gets only_inner'

mutant CO-FC4 "$IDX" \
  '                    self.outside_singleton_defs.push((target, nesting.to_vec(), md.clone()));' \
  '                    self.outside_singleton_defs.push((target, Vec::new(), md.clone()));' \
  outside_def_resolves_in_its_lexical_scope \
  'the walker drops the def site nesting: the top-level Fpl gets only_inner'

mutant CO-FC5 "$IDX" \
  '                method.sig = None;
                method.arity_unknown = true;' \
  '                method.sig = None;' \
  outside_def_twice_has_no_provable_arity \
  'a second outside def keeps the first arity: false E0102'

mutant CO-FC6 "$IDX" \
  '                poison_contract(slot.insert(method_sig(&md, file, &nesting)));' \
  '                let _ = slot.insert(method_sig(&md, file, &nesting));' \
  outside_def_never_carries_a_contract \
  'an outside def keeps its sig as a contract: false E0103'

mutant CO-FC7 "$IDX" \
  '                method.sig = None;
                method.arity_unknown = true;' \
  '                method.sig = None;
                method.arity_unknown = method.nesting == nesting;' \
  outside_def_redefinition_drops_the_contract \
  'the replaced in-body sig stays a contract: false E0103'

mutant CO-FC8 "$IDX" \
  '                method.sig = None;
                method.arity_unknown = true;' \
  '                method.sig = None;
                method.arity_unknown = method.nesting == nesting;' \
  outside_def_replacing_an_in_body_def_proves_nothing \
  'the replaced in-body def keeps its arity and return type: false E0102 and E0101'

mutant CO-FC9 "$IDX" \
  '                method.sig = None;
                method.arity_unknown = true;' \
  '                method.arity_unknown = true;' \
  outside_def_replacing_an_rbs_signed_def_drops_the_signature \
  'the replaced #: signature still types the caller: false E0101'

mutant CO-FC10 "$IDX" \
  '        let Some(id) = index.resolve_const_through_aliases(&nesting, &target) else { continue };' \
  '        let Some(id) = index.resolve_const_through_aliases(&nesting, &target).or_else(|| index.by_path.get(target.trim_start_matches("::")).copied()) else { continue };' \
  outside_def_on_an_unresolved_receiver_files_nothing \
  'an unresolved receiver falls back to its spelling: the top-level Fpu gets only_inner'

mutant CO-FC11 "$IDX" \
  '        if md.name == "method_missing" {
            class.singleton_unreadable = true;
            continue;
        }
' \
  '' \
  outside_method_missing_silences_only_the_class_object \
  'method_missing is filed as an ordinary method: false E0101'

mutant CO-FC12 "$IDX" \
  '        if md.name == "method_missing" {
            class.singleton_unreadable = true;' \
  '        if md.name == "method_missing" {
            class.open = true;' \
  outside_method_missing_silences_only_the_class_object \
  'method_missing opens the instance track too'

mutant CO-FC13 "$IDX" \
  '    let Some(parens) = node.as_parentheses_node() else { return const_path_str(node) };
    let body = parens.body()?;
    def_receiver_path(&sole_statement(&body).unwrap_or(body))' \
  '    const_path_str(node)' \
  outside_def_reads_a_parenthesized_receiver \
  'a parenthesized receiver files nothing: false E0101'

mutant CO-FC14 "$IDX" \
  '    def_receiver_path(&sole_statement(&body).unwrap_or(body))' \
  '    def_receiver_path(&body)' \
  outside_def_reads_a_parenthesized_receiver \
  'a doubly parenthesized receiver files nothing'

mutant CO-FC15 "$IDX" \
  '            self.note_unproven_singleton_def(target, name, span_of(&node.as_node()));
        }
        self.note_hidden_def(node);' \
  '            let _ = (target, name);
        }
        self.note_hidden_def(node);' \
  outside_def_in_a_method_body_answers_only_its_name \
  'an outside def in a method body files nothing: false E0101'

mutant CO-FC16 "$IDX" \
  '        let mut md = MethodDef::synthetic(name, 0, span);
        md.arity_unknown = true;
        self.unproven_singleton_defs' \
  '        let md = MethodDef::synthetic(name, 0, span);
        self.unproven_singleton_defs' \
  outside_def_in_a_block_answers_only_its_name \
  'an unproven def claims arity 0: false E0102'

mutant CO-FC17 "$IDX" \
  'filter(|(_, _, md)| !walked.contains(&md.def_span))' \
  'filter(|(_, _, md)| walked.is_empty() || !md.name.is_empty())' \
  single_outside_def_still_accuses \
  'every walked def is recorded twice and loses its arity'

mutant CO-FC18 "$IDX" \
  '        self.note_define_singleton(node);
' \
  '' \
  outside_define_singleton_method_answers_only_its_name \
  'X.define_singleton_method(:m) files nothing: false E0101'

mutant CO-FC19 "$IDX" \
  '        self.unproven_singleton_defs.push((target, self.nesting.clone(), md));' \
  '        self.unproven_singleton_defs.push((target, Vec::new(), md));' \
  outside_def_in_a_method_body_answers_only_its_name \
  'the unproven def drops its nesting: the top-level Fqi gets inner'

mutant CO-RA1 "$IDX" \
  '        Err(_) if c.on_attr && check_rbs_type(body).is_ok() => None,
' \
  '' \
  trailing_attr_type_is_silent \
  'the attribute type is a malformed signature: false E0105'

mutant CO-RA2 "$IDX" \
  '        Err(_) if c.on_attr && check_rbs_type(body).is_ok() => None,' \
  '        Err(_) if c.on_attr => None,' \
  malformed_attr_type_and_bare_type_above_a_def_still_warn \
  'a malformed trailing comment goes silent'

mutant CO-RA3 "$IDX" \
  '        Ok(_) if c.on_attr => None,
' \
  '' \
  trailing_attr_method_type_never_signs_the_next_def \
  'the attribute signature types the next def: false E0101'

mutant CO-RA4 "$IDX" \
  '        Err(_) if c.on_attr && check_rbs_type(body).is_ok() => None,' \
  '        Err(_) if check_rbs_type(body).is_ok() => None,' \
  malformed_attr_type_and_bare_type_above_a_def_still_warn \
  'a bare type above a def goes silent'

mutant CO-RA5 "$RBS" \
  '        return Err("expected a name after `::`".to_string());
' \
  '' \
  malformed_attr_type_and_bare_type_above_a_def_still_warn \
  'a dangling Process:: goes silent'

mutant CO-PD1 "$CHK" \
  '                    self.check_prefixed_defs(scope, class, in_singleton, &call, true);' \
  '                    let _ = &call;' \
  def_behind_a_visibility_macro_is_checked_on_its_own_track \
  'a prefixed body is not checked'

mutant CO-PD2 "$CHK" \
  '        let kept = kept && crate::index::is_visibility_macro(call);' \
  '' \
  def_behind_an_unknown_macro_proves_no_arity_or_type \
  'a replaced body takes the signature filed under its name: false E0101'

mutant CO-PD3 "$CHK" \
  '        Some(r) if r.as_self_node().is_some() => (class, true),' \
  '        Some(r) if r.as_self_node().is_some() => (class, in_singleton),' \
  def_behind_a_visibility_macro_is_checked_on_its_own_track \
  '`private_class_method def self.x` is checked on the instance track'

mutant CO-PD4 "$CHK" \
  '                self.check_prefixed_defs(scope, class, in_singleton, &inner, kept);' \
  '                let _ = &inner;' \
  def_behind_an_unknown_macro_is_checked \
  'a def two calls deep is not checked'

mutant CO-PD5 "$CHK" \
  '        call.arguments().map(|a| a.arguments().iter().collect()).unwrap_or_default()
    } else {
        conditional_children(node)' \
  '        let _ = call;
        Vec::new()
    } else {
        conditional_children(node)' \
  def_behind_a_visibility_macro_keeps_its_return_type \
  'a filed def is not found behind its macro'

mutant CO-PD6 "$CHK" \
  '            join_envs(env, &[skipped, ran]);' \
  '            let _ = skipped;
            *env = ran;' \
  index_write_value_may_not_run \
  'a conditional value always runs: false E0101'

mutant CO-PD7 "$CHK" \
  '        let (receiver, args, value) = parts;' \
  '        let (_, args, value) = parts;
        let receiver: Option<Node<'"'"'_>> = None;' \
  index_write_is_checked \
  'the receiver of an index write is not checked'

mutant CO-PD8 "$CHK" \
  '        let (receiver, args, value) = parts;' \
  '        let (receiver, _, value) = parts;
        let args: Option<ruby_prism::ArgumentsNode<'"'"'_>> = None;' \
  index_write_is_checked \
  'the arguments of an index write are not checked'

mutant CO-PD9 "$IDX" \
  '                self.walk_argument_defs(scope, nesting, frag_idx, in_singleton, &call);' \
  '' \
  def_behind_an_unknown_macro_proves_no_arity_or_type \
  'a def passed to a call is not filed: false E0101'

mutant CO-PD10 "$IDX" \
  '                md.arity_unknown = true;
                md.sig = None;' \
  '                md.sig = None;' \
  def_behind_an_unknown_macro_proves_no_arity_or_type \
  'a replaceable def proves its arity: false E0102'

mutant CO-PD11 "$IDX" \
  '                md.arity_unknown = true;
                md.sig = None;' \
  '                md.arity_unknown = true;' \
  def_behind_an_unknown_macro_proves_no_arity_or_type \
  'a replaceable def proves its signature: false E0101'

mutant CO-PD12 "$IDX" \
  '            self.outside_singleton_defs.truncate(outside);' \
  '            let _ = outside;' \
  def_behind_an_unknown_macro_proves_no_arity_or_type \
  'a replaceable `def X.m` proves its arity: false E0102'

mutant CO-PD13 "$IDX" \
  '.filter(holds_def)' \
  '.filter(|arg| arg.as_def_node().is_some())' \
  definitions_and_writes_behind_a_prefix_are_seen \
  '`private memoize def x` is not filed: false E0101'

mutant CO-PD14 "$IDX" \
  '                                if is_attr_macro(&arg) {' \
  '                                if false {' \
  definitions_and_writes_behind_a_prefix_are_seen \
  '`private attr_reader :x` is not filed: false E0101'

mutant CO-PD15 "$IDX" \
  '        let kept = is_visibility_macro(call);
        for arg' \
  '        let kept = false;
        for arg' \
  def_behind_a_visibility_macro_keeps_its_return_type \
  '`private def x` proves nothing'

mutant CO-PD16 "$CHK" \
  '        Some(_) => (None, false),' \
  '        Some(_) => (class, in_singleton),' \
  def_on_another_object_has_an_unknown_self \
  '`def X.m` runs on the class it is written in: false E0101'

mutant CO-PD17 "$CHK" \
  '            join_envs(env, &[skipped, ran]);' \
  '            *env = ran.clone();
            join_envs(env, &[skipped, ran]);' \
  index_write_value_may_not_run \
  'a local only the value writes is always set: false E0101'

# CO-OA*: argument counts against an open class's own `def`, keyword
# arguments, and whose methods a block in a method body defines. Each
# mutant's last line says what breaks.
mutant CO-OA1 "$CHK" \
  '                    self.check_open_arity(call, (c, false), &name, given, msg_loc);' \
  '' \
  open_class_reports_a_wrong_count \
  'an open class'\''s own instance `def` is not read'

mutant CO-OA2 "$CHK" \
  '                        self.check_open_arity(call, (c, true), &name, given, msg_loc);' \
  '' \
  open_class_reports_a_wrong_count \
  'an open class'\''s own class method is not read'

mutant CO-OA3 "$CHK" \
  '            KeywordHash::Unreadable => None,' \
  '            KeywordHash::Unreadable => Some(positional),' \
  unread_arguments \
  '`name => 2` read as a keyword that adds nothing'

mutant CO-OA4 "$CHK" \
  '            KeywordHash::Symbols if m.rewritten => None,
' \
  '' \
  two_definitions_and_keywords \
  'the last of two bodies decides whether keywords are taken'

mutant CO-OA5 "$CHK" \
  'm.keywords.is_empty() && !m.kwrest => Some(positional + 1)' \
  'm.keywords.is_empty() && !m.kwrest => Some(positional)' \
  open_class_reports_a_wrong_count \
  'keywords passed to a method that takes none are not counted'

mutant CO-OA6 "$CHK" \
  'm.keywords.is_empty() && !m.kwrest => Some' \
  'm.keywords.is_empty() => Some' \
  open_class_reports_a_wrong_count \
  'keywords passed to a `**rest` count as a position'

mutant CO-OA7 "$CHK" \
  'positional: (!splatted).then_some(pos_args.len())' \
  'positional: Some(pos_args.len())' \
  unread_arguments \
  'a splat counts as nothing'

mutant CO-OA8 "$CHK" \
  'if !(outside && self.index.answers_missing(c, singleton))' \
  'if !(outside && false)' \
  private_with_method_missing \
  'a private `def` called from outside accused past `method_missing`'

mutant CO-OA10 "$IDX" \
  '            if self.include_time_code.contains(&a) {
                return None;
            }
            if let' \
  '            if let' \
  include_runs_code \
  'an included hook that redefines the method is ignored'

mutant CO-OA11 "$IDX" \
  '            if singleton && class.is_module && a != id {
                continue;
            }
            // A prepend' \
  '            // A prepend' \
  module_singleton_method \
  'an included module'\''s own class method answers'

mutant CO-OA12 "$IDX" \
  '            if class.hides_names() {
                return None;
            }
        }
        None' \
  '        }
        None' \
  open_class_in_front \
  'an open class that lacks the name is walked past'

mutant CO-OA13 "$IDX" \
  'method.file == caller || class.body_files == [method.file]' \
  'true' \
  two_unrelated_classes_share_a_path \
  'one path is one class'

mutant CO-OA14 "$IDX" \
  'method.file == caller || class.body_files == [method.file]' \
  'class.body_files == [method.file]' \
  two_unrelated_classes_share_a_path \
  'the file that writes the `def` no longer settles it'

mutant CO-OA15 "$IDX" \
  '    if says_something && !class' \
  '    if !class' \
  a_bare_namespace_is_not_a_second_body \
  'a bare namespace counts as a second body'

mutant CO-OA16 "$IDX" \
  '            && !method.rewritten
            && !method.abstract_stub' \
  '            && !method.abstract_stub' \
  two_definitions \
  'one of two bodies is picked'

mutant CO-OA17 "$IDX" \
  '            && !method.abstract_stub
            && !class.rewrites' \
  '            && !class.rewrites' \
  abstract_stub \
  'a stub'\''s signature is read as the one that runs'

mutant CO-OA19 "$IDX" \
  '            && !class.rewrites.spells(name)
' \
  '' \
  macro_names_the_method \
  '`memoize :tie` is ignored'

mutant CO-OA20 "$IDX" \
  '&& bare.match_indices(n).any(' \
  '&& n == bare && bare.match_indices(n).any(' \
  macro_derives_the_name \
  'only the exact name is a mention'

mutant CO-OA21 "$IDX" \
  '            && !self.has_method_added(owner)
' \
  '' \
  method_added \
  '`method_added` is ignored'

mutant CO-OA24 "$IDX" \
  '            && !self.family_redefines(owner, name, singleton)
' \
  '' \
  subclass_overrides \
  'a subclass'\''s `def` is ignored'

mutant CO-OA25 "$IDX" \
  'filter(|_| !singleton).map(|m| m.class)' \
  'filter(|_| false).map(|m| m.class)' \
  includer_overrides \
  'an includer'\''s `def` is ignored'

mutant CO-OA26 "$IDX" \
  '                                self.fragments[i].rewrites.names.insert(nested_name);
' \
  '' \
  singleton_definition_in_a_block \
  'an object'\''s own `def self.x` is forgotten'

mutant CO-OA27 "$IDX" \
  '        self.fragments[i].rewrites.names.insert(lit.name.clone());
' \
  '' \
  own_singleton_method \
  'an object'\''s `define_singleton_method` is forgotten'

mutant CO-OA31 "$IDX" \
  '            frag.rewrites.any = true;
            frag.body_unreadable' \
  '            frag.body_unreadable' \
  class_in_a_block \
  'a second body inside a block is ignored'

mutant CO-OA32 "$IDX" \
  '            class.open = true;
            class.rewrites.any = true;
            if let' \
  '            class.open = true;
            if let' \
  singleton_class_patch \
  'an unread patch of the class object is ignored'

mutant CO-OA33 "$IDX" \
  '    class.open = true;
    class.rewrites.any = true;
' \
  '    class.open = true;
' \
  load_hook \
  'a load hook'\''s block is ignored'

mutant CO-OA34 "$IDX" \
  '            b"eval" => true,' \
  '            b"eval" => false,' \
  bare_eval \
  'a bare `eval` in the body is ignored'

mutant CO-OA36 "$IDX" \
  '                None => true,
            },
            b"define_method"' \
  '                None => false,
            },
            b"define_method"' \
  computed_send_name \
  '`send(name)` in the body is ignored'

mutant CO-OA37 "$IDX" \
  '                Some(inner) => Self::defines_unread_name_with(inner.as_bytes(), &args[1..]),' \
  '                Some(_) => false,' \
  computed_send \
  '`send(:define_method, name)` is ignored'

mutant CO-OA38 "$IDX" \
  '            _ if is_definer_name(name) => args
                .iter()
                .any(' \
  '            _ if is_definer_name(name) => args
                .iter()
                .take(0)
                .any(' \
  computed_alias \
  '`alias_method(name, :x)` is ignored'

mutant CO-OA39 "$IDX" \
  '            b"define_method" | b"define_singleton_method" => {
                args.first().is_none_or(|a| literal_method_name(a).is_none())
            }
            _ if' \
  '            b"define_method" | b"define_singleton_method" => false,
            _ if' \
  computed_define_method \
  'a computed `define_method` is ignored'

mutant CO-OA40 "$IDX" \
  '            b"instance_methods" | b"public_instance_methods"' \
  '            b"itself_methods" | b"public_instance_methods"' \
  own_methods_listed \
  'a class that lists its own methods is read as naming none'

mutant CO-OA41 "$IDX" \
  '        if self.blocks > 0 {
            self.literal' \
  '        if false {
            self.literal' \
  block_defines_the_name \
  'a `def` in a macro'\''s block is forgotten'

mutant CO-OA42 "$IDX" \
  '_: &ruby_prism::InterpolatedSymbolNode<'\''pr>) {
        self.found.any = true;' \
  '_: &ruby_prism::InterpolatedSymbolNode<'\''pr>) {' \
  computed_symbol \
  'a computed symbol is ignored'

mutant CO-OA43 "$IDX" \
  '    fn visit_string_node(&mut self, node: &ruby_prism::StringNode<'\''pr>) {
        self.literal(node.unescaped());
    }

    /// A computed' \
  '    /// A computed' \
  constant_lists_the_name \
  'a name spelled as a string is ignored'

mutant CO-OA47 "$IDX" \
  '            class.track(singleton).contains_key(name)
                || class.rewrites.any
' \
  '            class.track(singleton).contains_key(name)
' \
  subclass_evals \
  'a subclass'\''s unread body is ignored'

mutant CO-OA48 "$IDX" \
  '                || class.rewrites.unread_mixin
                || class.rewrites.spells(name)
' \
  '                || class.rewrites.unread_mixin
' \
  subclass_macro_names_the_method \
  'a subclass'\''s `memoize :tie` is ignored'

mutant CO-OA49 "$IDX" \
  '
                || self.mixin_may_answer(class, name, singleton)' \
  '' \
  unread_include_in_a_subclass \
  'a subclass'\''s unread include is ignored'

mutant CO-OA50 "$IDX" \
  'if self.include_time_code.contains(&kid)
                    || self' \
  'if self' \
  subclass_include_runs_code \
  'a subclass'\''s include hook is ignored'

mutant CO-OA51 "$IDX" \
  'front.iter().take_while(|&&a| a != owner).any(' \
  'front.iter().take(1).any(' \
  subclass_mixin_overrides \
  'only the subclass'\''s own `def` is looked at'

mutant CO-OA52 "$IDX" \
  '            if self.elsewhere {
                return;
            }
' \
  '' \
  anonymous_class \
  'a `Class.new` block'\''s `def` is filed on the class around it'

mutant CO-OA53 "$IDX" \
  '                None if self.elsewhere && self.self_is_the_class && !names_its_target => {}
' \
  '' \
  anonymous_class_methods_stay_its_own \
  'a `Class.new` block'\''s `attr_accessor` is filed on the class around it'

mutant CO-OA54 "$IDX" \
  '    is_eval_name(name)
        || node.receiver().and_then(|r| const_path_str(&r)).is_some_and(' \
  '    node.receiver().and_then(|r| const_path_str(&r)).is_some_and(' \
  anonymous_class \
  'a `def` evaluated on a peer is filed on the class around it'

mutant CO-OA55 "$IDX" \
  '                if defines_name(&names, name) {
                    poison_rewritten(method);' \
  '                if defines_name(&names, name) {
                    poison_contract(method);' \
  extended_object \
  '`object.extend(M)` and `klass.prepend(M)` are ignored'

mutant CO-OA56 "$IDX" \
  '            self.extended_module_surface(class, name).is_some()
        } else' \
  '            false
        } else' \
  extended_module_in_front \
  'an open extended module is walked past'

mutant CO-OA57 "$IDX" \
  'None if self.elsewhere && self.self_is_the_class && !names_its_target' \
  'None if self.elsewhere && !names_its_target' \
  peer_definer_keeps_the_class_open \
  'a definer run on a peer closes the class around it: false E0101'

mutant CO-OA58 "$IDX" \
  '        class.singleton_methods.contains_key(name)
            || extended.any(' \
  '        extended.any(' \
  method_added \
  'the class'\''s own hook is ignored'

mutant CO-OA59 "$IDX" \
  '            || extended.any(|m| self.ancestors(m).0.iter().any(|&x| self.class(x).methods.contains_key(name)))' \
  '            || extended.any(|_| false)' \
  method_added_by_module \
  'an extended module'\''s hook is ignored'

mutant CO-OA60 "$IDX" \
  'if singleton { self.class_object_writes(class, "method_missing") }' \
  'if singleton { class.singleton_methods.contains_key("method_missing") }' \
  extended_method_missing \
  'an extended module'\''s `method_missing` is ignored'

mutant CO-OA63 "$IDX" \
  '                        || body_text.contains("prepend")
' \
  '' \
  prepend_later \
  'the prefilter drops the body that prepends'

mutant CO-OA64 "$IDX" \
  '                        || body_text.contains("extend")
' \
  '' \
  extend_on_a_subclass \
  'the prefilter drops the body that extends'

mutant CO-OA65 "$IDX" \
  'filter(|a| !Self::only_names(a))' \
  'filter(|_| true)' \
  open_class_reports_a_wrong_count \
  '`private :plain` counts as a macro that may replace `plain`'

mutant CO-OA66 "$IDX" \
  'filter(|a| !Self::only_names(a))' \
  'filter(|_| false)' \
  private_macro_names_the_method \
  '`private loosen(:tie)` is not read'

mutant CO-OA67 "$IDX" \
  '                b"alias_method" => aliases(),
' \
  '' \
  open_class_reports_a_wrong_count \
  '`alias_method :string, :tie` counts as a macro that may replace `tie`'

mutant CO-OA68 "$IDX" \
  'self.blocks == 0 && first.is_some_and' \
  'first.is_some_and' \
  alias_method_in_a_block \
  'an `alias_method` in a macro'\''s block is not read'

mutant CO-OA69 "$IDX" \
  'first.is_some_and(|a| a.as_symbol_node().is_some()) &&' \
  'first.is_some() &&' \
  alias_method_string \
  '`alias_method '\''tie'\'', :loose` is not read'

mutant CO-OA70 "$IDX" \
  '        if self.blocks > 0 || node.new_name().as_symbol_node().is_none() {' \
  '        if true {' \
  open_class_reports_a_wrong_count \
  '`alias twine tie` counts as a macro that may replace `tie`'

mutant CO-OA71 "$IDX" \
  '        if self.blocks > 0 || node.new_name().as_symbol_node().is_none() {' \
  '        if node.new_name().as_symbol_node().is_none() {' \
  alias_in_a_block \
  'an `alias` in a macro'\''s block is not read'

mutant CO-OA72 "$IDX" \
  '        if self.blocks > 0 || node.new_name().as_symbol_node().is_none() {' \
  '        if self.blocks > 0 {' \
  computed_alias_keyword \
  'an alias with a computed name is not read'

mutant CO-OA73 "$IDX" \
  '            if let Some(block) = node.block() {
                self.visit(&block);
            }
            return;' \
  '            return;' \
  filter_block_defines_the_name \
  'the block of a known macro is not read'

mutant CO-OA74 "$IDX" \
  '            && !class.rewrites.any
            && !class.rewrites.remixes
' \
  '            && !class.rewrites.remixes
' \
  bare_eval \
  'a body nobody can read is ignored'

mutant CO-OA75 "$IDX" \
  '            && !class.rewrites.any
            && !class.rewrites.remixes
' \
  '            && !class.rewrites.any
' \
  extend_later \
  'a method body that mixes into `self` is ignored'

mutant CO-OA76 "$IDX" \
  '            && !self.inherited_code_rewrites(owner, name)
' \
  '' \
  project_macro_defines_the_method \
  'a project macro that names the method is ignored'

mutant CO-OA77 "$IDX" \
  'class.rewrites.remixes || class.rewrites.names.contains(name)' \
  'class.rewrites.names.contains(name)' \
  project_macro_prepends \
  'a project macro that prepends is ignored'

mutant CO-OA78 "$IDX" \
  '            (a != id && rewrites(class))
                || class
' \
  '            class
' \
  inherited_macro_defines_the_method \
  'a superclass'\''s macro is ignored'

mutant CO-OA79 "$IDX" \
  '                    || self.inherited_code_rewrites(kid, name)
' \
  '' \
  subclass_macro_defines_the_method \
  'a subclass'\''s macro is ignored'

mutant CO-OA80 "$IDX" \
  '                || class.rewrites.unread_mixin
' \
  '' \
  subclass_send_include \
  'a subclass'\''s unfiled include is ignored'

mutant CO-OA81 "$IDX" \
  '        self.note_unfiled_mixin(node);
' \
  '' \
  send_prepend_in_the_body \
  'an unfiled mixin in the class body is ignored'

mutant CO-OA82 "$IDX" \
  '        if call == MixinCall::Prepend {' \
  '        if false {' \
  computed_prepend \
  'an unfiled `prepend` is taken for an `include`'

mutant CO-OA83 "$IDX" \
  '        b"prepend" => Some((MixinCall::Prepend, args)),
' \
  '' \
  prepend_later \
  'a `prepend` is not a mixin'

mutant CO-OA84 "$IDX" \
  '        b"extend" => Some((MixinCall::Extend, args)),
' \
  '' \
  extend_later \
  'an `extend` is not a mixin'

mutant CO-OA85 "$IDX" \
  '            Some(inner) => mixin_of(inner.as_bytes(), &args[1..]),' \
  '            Some(_) => None,' \
  send_extend_later \
  '`send(:extend, M)` is not a mixin'

mutant CO-OA86 "$IDX" \
  '(args.len() > 1).then_some' \
  'false.then_some' \
  computed_send_later \
  '`send(name, M)` on `self` is not read'

mutant CO-OA87 "$IDX" \
  'call != MixinCall::Include || self_is_the_class || modules' \
  'call != MixinCall::Include || modules' \
  include_on_a_subclass \
  'a class method'\''s `include(mod)` is not read'

mutant CO-OA88 "$IDX" \
  '|| self_is_the_class || modules.iter().any(|m| const_path_str(m).is_some())' \
  '|| self_is_the_class' \
  singleton_include_later \
  'an `include` in an instance'\''s singleton class is not read'

mutant CO-OA89 "$IDX" \
  '                        || body_text.contains("include")
' \
  '' \
  include_on_a_subclass \
  'the prefilter drops the body that includes'

mutant CO-OA90 "$IDX" \
  '                        || body_text.contains("send")
' \
  '' \
  computed_send_later \
  'the prefilter drops the body that sends'

mutant CO-OA91 "$IDX" \
  '            None if names_a_setter(&args[0]) => None,
' \
  '' \
  a_computed_setter_is_no_mixin \
  '`send(:"#{name}=", value)` is taken for a mixin'

echo
if (( fail )); then
  echo 'RESULT: FAIL (a mutant was blind, unaccused, or the source was not restored)'
  exit 1
fi
echo 'RESULT: PASS (every mutant accused by its named test, source restored byte-identical)'
