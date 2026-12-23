"""Probe fixtures. Each probe: bug/ok file maps; header '# typed: <sigil>' +
require sorbet-runtime is prepended to every .rb. *_s variants strip sigs,
#: comments, T.let/T.cast/T.must wrappers and RBI files."""

PROBES = []


def P(name, group, bug, ok, **kw):
    d = {"name": name, "group": group,
         "bug": bug if isinstance(bug, dict) else {"main.rb": bug},
         "ok": ok if isinstance(ok, dict) else {"main.rb": ok}}
    d.update(kw)
    PROBES.append(d)


def cls(body, call):
    return f"class A\n  extend T::Sig\n{body}\nend\n{call}\n"


# ---------------- sig DSL ----------------
F_INT = "  sig { params(x: Integer).returns(String) }\n  def f(x) = x.to_s"
P("sig_param_literal", "sig", cls(F_INT, 'A.new.f("a")'), cls(F_INT, "A.new.f(1)"))
P("sig_param_variable", "sig", cls(F_INT, 's = "a"\nA.new.f(s)'), cls(F_INT, "s = 1\nA.new.f(s)"))
P("sig_param_call_result", "sig", cls(F_INT, 'A.new.f("a".upcase)'), cls(F_INT, "A.new.f(1.succ)"))
P("sig_param_nil_literal", "sig", cls(F_INT, "A.new.f(nil)"), cls(F_INT, "A.new.f(2)"))
P("sig_return_literal", "sig",
  cls("  sig { returns(String) }\n  def f = 1", "A.new.f"),
  cls("  sig { returns(String) }\n  def f = \"1\"", "A.new.f"))
P("sig_return_inferred", "sig",
  cls("  sig { returns(String) }\n  def f\n    y = 1\n    y + 1\n  end", "A.new.f"),
  cls("  sig { returns(String) }\n  def f\n    y = 1\n    y.to_s\n  end", "A.new.f"))
P("sig_types_consumer", "sig",
  cls("  sig { returns(Integer) }\n  def f = send(:Integer, \"1\")", "A.new.f.upcase"),
  cls("  sig { returns(Integer) }\n  def f = send(:Integer, \"1\")", "A.new.f.succ"))
P("sig_void", "sig",
  cls("  sig { void }\n  def f = 1", "A.new.f.succ"),
  cls("  sig { void }\n  def f = 1", "A.new.f\nnil"))
P("sig_default_param", "sig",
  cls("  sig { params(x: Integer).void }\n  def f(x = 1); end", 'A.new.f("a")'),
  cls("  sig { params(x: Integer).void }\n  def f(x = 1); end", "A.new.f(2)"))
P("sig_kwarg", "sig",
  cls("  sig { params(x: Integer).void }\n  def f(x:); end", 'A.new.f(x: "a")'),
  cls("  sig { params(x: Integer).void }\n  def f(x:); end", "A.new.f(x: 2)"))
P("sig_kwarg_optional", "sig",
  cls("  sig { params(x: Integer).void }\n  def f(x: 1); end", 'A.new.f(x: "a")'),
  cls("  sig { params(x: Integer).void }\n  def f(x: 1); end", "A.new.f(x: 2)"))
P("sig_rest", "sig",
  cls("  sig { params(xs: Integer).void }\n  def f(*xs); end", 'A.new.f(1, "a")'),
  cls("  sig { params(xs: Integer).void }\n  def f(*xs); end", "A.new.f(1, 2)"))
P("sig_rest_return", "sig",
  cls("  sig { params(xs: Integer).returns(String) }\n  def f(*xs) = 1", "A.new.f(1)"),
  cls("  sig { params(xs: Integer).returns(String) }\n  def f(*xs) = \"1\"", "A.new.f(1)"))
P("sig_kwrest", "sig",
  cls("  sig { params(o: Integer).void }\n  def f(**o); end", 'A.new.f(a: "x")'),
  cls("  sig { params(o: Integer).void }\n  def f(**o); end", "A.new.f(a: 1)"))
BLK = "  sig { params(blk: T.proc.params(x: Integer).void).void }\n  def f(&blk) = blk.call(1)"
P("sig_block_param_type", "sig", cls(BLK, "A.new.f { |x| x.upcase }"), cls(BLK, "A.new.f { |x| x.succ }"))
P("sig_block_return_contract", "sig",
  cls("  sig { params(blk: T.proc.void).returns(String) }\n  def f(&blk) = 1", "A.new.f {}"),
  cls("  sig { params(blk: T.proc.void).returns(String) }\n  def f(&blk) = \"1\"", "A.new.f {}"))
PRC = "  sig { params(g: T.proc.returns(Integer)).returns(Integer) }\n  def f(g) = g.call"
P("sig_proc_type", "sig", cls(PRC, 'A.new.f(-> { "a" })'), cls(PRC, "A.new.f(-> { 1 })"))
BIND = "  sig { params(blk: T.proc.bind(String).void).void }\n  def f(&blk) = \"x\".instance_exec(&blk)"
P("sig_bind", "sig", cls(BIND, "A.new.f { zork }"), cls(BIND, "A.new.f { upcase }"))
P("sig_override_incompatible", "sig",
  "class B\n  extend T::Sig\n  sig { overridable.params(x: Integer).void }\n  def m(x); end\nend\nclass C < B\n  sig { override.params(x: String).void }\n  def m(x); end\nend\nC.new.m(\"a\")\n",
  "class B\n  extend T::Sig\n  sig { overridable.params(x: Integer).void }\n  def m(x); end\nend\nclass C < B\n  sig { override.params(x: Integer).void }\n  def m(x); end\nend\nC.new.m(1)\n")
P("sig_override_no_parent", "sig",
  "class C\n  extend T::Sig\n  sig { override.void }\n  def m; end\nend\nC.new.m\n",
  "class C\n  extend T::Sig\n  sig { void }\n  def m; end\nend\nC.new.m\n")
P("sig_final_method", "sig",
  "class B\n  extend T::Sig\n  sig(:final) { void }\n  def m; end\nend\nclass C < B\n  def m; end\nend\n",
  "class B\n  extend T::Sig\n  sig(:final) { void }\n  def m; end\nend\nclass C < B\n  def n; end\nend\nC.new.m\n")
P("sig_checked_never", "sig",
  cls("  sig { params(x: Integer).void.checked(:never) }\n  def f(x); end", 'A.new.f("a")'),
  cls("  sig { params(x: Integer).void.checked(:never) }\n  def f(x); end", "A.new.f(1)"))
P("sig_on_failure", "sig",
  cls("  sig { params(x: Integer).void.on_failure(:log) }\n  def f(x); end", 'A.new.f("a")'),
  cls("  sig { params(x: Integer).void.on_failure(:log) }\n  def f(x); end", "A.new.f(1)"))
TP = "  sig { type_parameters(:U).params(x: T.type_parameter(:U)).returns(T.type_parameter(:U)) }\n  def id(x) = x"
P("sig_type_parameters", "sig", cls(TP, "A.new.id(1).upcase"), cls(TP, "A.new.id(1).succ"))
ATTR = "  sig { returns(Integer) }\n  attr_reader :x\n  def initialize(v) = @x = v"
P("sig_attr_reader", "sig", cls(ATTR, "A.new(1).x.upcase"), cls(ATTR, "A.new(1).x.succ"))
P("sig_attr_writer", "sig",
  cls("  sig { params(x: Integer).returns(Integer) }\n  attr_writer :x", 'A.new.x = "s"'),
  cls("  sig { params(x: Integer).returns(Integer) }\n  attr_writer :x", "A.new.x = 1"))
P("sig_singleton_def", "sig",
  cls("  sig { params(x: Integer).void }\n  def self.f(x); end", 'A.f("a")'),
  cls("  sig { params(x: Integer).void }\n  def self.f(x); end", "A.f(1)"))
P("sig_class_shovel_self", "sig",
  cls("  class << self\n    extend T::Sig\n    sig { params(x: Integer).void }\n    def f(x); end\n  end", 'A.f("a")'),
  cls("  class << self\n    extend T::Sig\n    sig { params(x: Integer).void }\n    def f(x); end\n  end", "A.f(1)"))
P("sig_module_function", "sig",
  "module M\n  extend T::Sig\n  module_function\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nM.f(\"a\")\n",
  "module M\n  extend T::Sig\n  module_function\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nM.f(1)\n")
P("sig_without_runtime", "sig",
  "class A\n  T::Sig::WithoutRuntime.sig { params(x: Integer).void }\n  def f(x); end\nend\nA.new.f(\"a\")\n",
  "class A\n  T::Sig::WithoutRuntime.sig { params(x: Integer).void }\n  def f(x); end\nend\nA.new.f(1)\n")
INIT = "  sig { params(x: Integer).void }\n  def initialize(x); end"
P("sig_initialize_new", "sig", cls(INIT, 'A.new("a")'), cls(INIT, "A.new(1)"))
P("sig_arity", "sig", cls(F_INT, "A.new.f(1, 2)"), cls(F_INT, "A.new.f(1)"))
P("sig_generic_param_elem", "sig",
  cls("  sig { params(xs: T::Array[Integer]).void }\n  def f(xs); end", 'A.new.f(["a"])'),
  cls("  sig { params(xs: T::Array[Integer]).void }\n  def f(xs); end", "A.new.f([1])"))
P("sig_generic_return_elem", "sig",
  cls("  sig { returns(T::Array[String]) }\n  def f = send(:Array, \"a\")", "A.new.f.first.zork"),
  cls("  sig { returns(T::Array[String]) }\n  def f = send(:Array, \"a\")", "A.new.f.first.upcase"))
P("sig_abstract_method", "helpers",
  "module I\n  extend T::Sig\n  extend T::Helpers\n  interface!\n  sig { abstract.void }\n  def m; end\nend\nclass C\n  include I\nend\nC.new\n",
  "module I\n  extend T::Sig\n  extend T::Helpers\n  interface!\n  sig { abstract.void }\n  def m; end\nend\nclass C\n  extend T::Sig\n  include I\n  sig { override.void }\n  def m; end\nend\nC.new.m\n")
P("abstract_instantiate", "helpers",
  "class A\n  extend T::Helpers\n  abstract!\nend\nA.new\n",
  "class A\n  extend T::Helpers\n  abstract!\nend\nclass B < A; end\nB.new\n")
P("final_class_subclass", "helpers",
  "class A\n  extend T::Helpers\n  final!\nend\nclass B < A; end\n",
  "class A\n  extend T::Helpers\n  final!\nend\nA.new\n")
P("sealed_subclass_other_file", "helpers",
  {"main.rb": "class A\n  extend T::Helpers\n  sealed!\nend\nrequire_relative \"other\"\n", "other.rb": "class B < A; end\n"},
  {"main.rb": "class A\n  extend T::Helpers\n  sealed!\nend\nclass B < A; end\nB.new\n"})
P("mixes_in_class_methods", "helpers",
  "module M\n  extend T::Helpers\n  module CM\n    def cm = 1\n  end\n  mixes_in_class_methods(CM)\nend\nclass C\n  include M\nend\nC.nope\n",
  "module M\n  extend T::Helpers\n  module CM\n    def cm = 1\n  end\n  mixes_in_class_methods(CM)\nend\nclass C\n  include M\nend\nC.cm.succ\n", strip=False)
P("requires_ancestor", "helpers",
  "module M\n  extend T::Helpers\n  requires_ancestor { String }\n  def shout = upcase\nend\nclass C\n  include M\nend\n",
  "module M\n  extend T::Helpers\n  requires_ancestor { String }\n  def shout = upcase\nend\nclass C < String\n  include M\nend\nC.new(\"a\").shout\n")

# ---------------- Types ----------------
def ptype(name, ty, bad, good, group="types", **kw):
    body = f"  sig {{ params(x: {ty}).void }}\n  def f(x); end"
    P(name, group, cls(body, f"A.new.f({bad})"), cls(body, f"A.new.f({good})"), **kw)


ptype("t_nilable_param", "T.nilable(Integer)", '"a"', "nil")
ptype("t_any_param", "T.any(Integer, String)", ":sym", '"a"')
ptype("t_all_param", "T.all(Comparable, Integer)", '"a".to_sym', "1")
ptype("t_boolean_param", "T::Boolean", '"a"', "true")
ptype("t_class_of_param", "T.class_of(Integer)", "String", "Integer")
ptype("t_class_generic_param", "T::Class[Integer]", "1", "Integer")
ptype("t_module_param", "T::Module[Comparable]", "1", "Comparable")
ptype("t_set_param", "T::Set[Integer]", "[1]", "Set[1]")
ptype("t_range_param", "T::Range[Integer]", "[1]", "(1..2)")
ptype("t_enumerable_param", "T::Enumerable[Integer]", "1", "[1]")
ptype("t_enumerator_param", "T::Enumerator[Integer]", "[1]", "[1].each")
ptype("t_lazy_param", "T::Enumerator::Lazy[Integer]", "[1]", "[1].lazy")
ptype("t_tuple_param", "[Integer, String]", '["a", 1]', '[1, "a"]')
ptype("t_shape_param", "{a: Integer}", '{a: "s"}', "{a: 1}")
ptype("t_nested_generic_param", "T::Hash[String, T::Array[Integer]]", '{"a" => ["x"]}', '{"a" => [1]}')
P("t_type_alias", "types",
  "class A\n  extend T::Sig\n  Id = T.type_alias { Integer }\n  sig { params(x: Id).void }\n  def f(x); end\nend\nA.new.f(\"a\")\n",
  "class A\n  extend T::Sig\n  Id = T.type_alias { Integer }\n  sig { params(x: Id).void }\n  def f(x); end\nend\nA.new.f(1)\n")


def rtype(name, ty, body, bad, good, group="types", **kw):
    b = f"  sig {{ returns({ty}) }}\n  def g = {body}"
    P(name, group, cls(b, f"A.new.g{bad}"), cls(b, f"A.new.g{good}"), **kw)


rtype("t_nilable_return_receiver", "T.nilable(String)", 'send(:String, "a")', ".upcase", "&.upcase",
      note="bug runs clean at runtime: value is 'a'")
rtype("t_untyped_return", "T.untyped", "1", ".upcase", ".succ")
rtype("t_class_of_return", "T.class_of(Integer)", "send(:Integer, \"1\").class", ".zork", ".sqrt(4)")
rtype("t_class_generic_return", "T::Class[Integer]", "send(:Integer, \"1\").class", ".zork", ".sqrt(4)")
rtype("t_set_return", "T::Set[Integer]", "Set[send(:Integer, \"1\")]", ".zork", ".add(2)")
rtype("t_range_return", "T::Range[Integer]", "(1..send(:Integer, \"2\"))", ".zork", ".first")
rtype("t_tuple_return", "[Integer, String]", "send(:Array, [1, \"a\"])", ".first.upcase", ".first.succ")
rtype("t_shape_return", "{a: Integer}", "send(:Hash, {a: 1})", "[:a].upcase", "[:a]")
P("t_noreturn", "types",
  cls("  sig { returns(T.noreturn) }\n  def die = 1", "A.new.die"),
  cls("  sig { returns(T.noreturn) }\n  def die = raise(\"x\")", "begin\n  A.new.die\nrescue\n  nil\nend"))
P("t_anything", "types",
  cls("  sig { params(x: T.anything).void }\n  def f(x) = x.zork", "A.new.f(1)"),
  cls("  sig { params(x: T.anything).void }\n  def f(x) = x.to_s", "A.new.f(1)"))
P("t_self_type", "types",
  "class A\n  extend T::Sig\n  sig { returns(T.self_type) }\n  def me = self\nend\nclass B < A\n  def bonly = 1\nend\nA.new.me.bonly\n",
  "class A\n  extend T::Sig\n  sig { returns(T.self_type) }\n  def me = self\nend\nclass B < A\n  def bonly = 1\nend\nB.new.me.bonly\n")
P("t_attached_class", "types",
  "class A\n  extend T::Sig\n  sig { returns(T.attached_class) }\n  def self.make = new\nend\nclass B < A\n  def bonly = 1\nend\nA.make.bonly\n",
  "class A\n  extend T::Sig\n  sig { returns(T.attached_class) }\n  def self.make = new\nend\nclass B < A\n  def bonly = 1\nend\nB.make.bonly\n")

# ---------------- Structs / enums ----------------
ST = "class Pt < T::Struct\n  prop :x, Integer\n  const :y, String, default: \"d\"\n  prop :n, T.nilable(String)\n  prop :z, Integer, factory: -> { 3 }\nend\n"
P("struct_prop_type", "struct", ST + 'Pt.new(x: "a")\n', ST + "Pt.new(x: 1)\n", strip=False)
P("struct_missing_required", "struct", ST + "Pt.new\n", ST + "Pt.new(x: 1)\n", strip=False)
P("struct_unknown_kwarg", "struct", ST + "Pt.new(x: 1, w: 2)\n", ST + "Pt.new(x: 1, n: nil)\n", strip=False)
P("struct_reader_type", "struct", ST + "Pt.new(x: 1).x.upcase\n", ST + "Pt.new(x: 1).x.succ\n", strip=False)
P("struct_const_no_writer", "struct", ST + 'Pt.new(x: 1).y = "b"\n', ST + 'p = Pt.new(x: 1)\np.x = 2\np.y.upcase\n', strip=False)
P("struct_default_factory", "struct", ST + "Pt.new(x: 1).z.upcase\n", ST + "Pt.new(x: 1).z.succ\nPt.new(x: 1).y.upcase\n", strip=False)
P("struct_nilable_prop", "struct", ST + "Pt.new(x: 1).n.upcase\n", ST + "Pt.new(x: 1).n&.upcase\n", strip=False)
P("struct_setter_type", "struct", ST + 'p = Pt.new(x: 1)\np.x = "s"\n', ST + "p = Pt.new(x: 1)\np.x = 5\n", strip=False)
IS = "class Im < T::ImmutableStruct\n  const :a, Integer\nend\n"
P("immutable_struct", "struct", IS + 'Im.new(a: "s")\n', IS + "Im.new(a: 1).a.succ\n", strip=False)
IX = "class Ix < T::InexactStruct\n  prop :a, Integer\nend\n"
# sorbet-runtime 0.6.13437 rejects an unknown kwarg on InexactStruct too (measured 2026-12-22).
P("inexact_struct", "struct", IX + 'Ix.new(a: "s")\n', IX + "Ix.new(a: 1).a.succ\n", strip=False)
EN = "class Suit < T::Enum\n  enums do\n    Spades = new\n    Hearts = new(\"h\")\n  end\nend\n"
P("enum_unknown_member", "struct", EN + "Suit::Clubs\n", EN + "Suit::Spades.serialize.upcase\nSuit::Hearts\n", strip=False)
P("enum_api", "struct", EN + "Suit.values.zork\n", EN + 'Suit.values.size\nSuit.deserialize("h")\nSuit.try_deserialize("x")\nSuit::Spades.serialize\n', strip=False)
EXH = EN + "class A\n  extend T::Sig\n  sig { params(s: Suit).returns(Integer) }\n  def f(s)\n    case s\n    when Suit::Spades then 1\n{EXTRA}    else T.absurd(s)\n    end\n  end\nend\nA.new.f(Suit::Spades)\n"
P("enum_exhaustive_absurd", "struct", EXH.replace("{EXTRA}", ""), EXH.replace("{EXTRA}", "    when Suit::Hearts then 2\n"),
  strip=False, note="bug runs clean: only Spades passed")

# ---------------- Generics ----------------
BOX = "class Box\n  extend T::Sig\n  extend T::Generic\n  Elem = type_member{BOUND}\n  sig { params(x: Elem).void }\n  def initialize(x) = @x = x\n  sig { returns(Elem) }\n  def get = @x\nend\n"
P("generic_type_member", "generics", BOX.replace("{BOUND}", "") + "Box[Integer].new(1).get.upcase\n",
  BOX.replace("{BOUND}", "") + "Box[Integer].new(1).get.succ\n", strip=False)
P("generic_arg_mismatch", "generics", BOX.replace("{BOUND}", "") + 'Box[Integer].new("a")\n',
  BOX.replace("{BOUND}", "") + "Box[Integer].new(1)\n", strip=False)
P("generic_upper_bound", "generics", BOX.replace("{BOUND}", " { {upper: Numeric} }") + 'Box[String].new("a")\n',
  BOX.replace("{BOUND}", " { {upper: Numeric} }") + "Box[Integer].new(1)\n", strip=False)
P("generic_fixed", "generics",
  "class Box\n  extend T::Sig\n  extend T::Generic\n  Elem = type_member { {fixed: Integer} }\n  sig { params(x: Elem).void }\n  def put(x); end\nend\nBox.new.put(\"a\")\n",
  "class Box\n  extend T::Sig\n  extend T::Generic\n  Elem = type_member { {fixed: Integer} }\n  sig { params(x: Elem).void }\n  def put(x); end\nend\nBox.new.put(1)\n", strip=False)
P("generic_variance_on_class", "generics",
  "class Box\n  extend T::Generic\n  Elem = type_member(:out)\nend\nBox.new\n",
  "module Src\n  extend T::Generic\n  interface!\n  Elem = type_member(:out)\nend\n", strip=False)
P("generic_type_template", "generics",
  "class Rep\n  extend T::Sig\n  extend T::Generic\n  Tm = type_template\n  sig { returns(Tm) }\n  def self.make = T.unsafe(1)\nend\nclass IntRep < Rep\n  Tm = type_template { {fixed: Integer} }\nend\nIntRep.make.upcase\n",
  "class Rep\n  extend T::Sig\n  extend T::Generic\n  Tm = type_template\n  sig { returns(Tm) }\n  def self.make = T.unsafe(1)\nend\nclass IntRep < Rep\n  Tm = type_template { {fixed: Integer} }\nend\nIntRep.make.succ\n", strip=False)

# ---------------- Assertions ----------------
P("t_let_local", "assert", 'x = T.let(1, String)\n', 'x = T.let("a", String)\nx.upcase\n')
P("t_let_types_consumer", "assert", 'x = T.let(send(:Integer, "1"), Integer)\nx.upcase\n',
  'x = T.let(send(:Integer, "1"), Integer)\nx.succ\n')
P("t_let_widen_local", "assert", 'x = T.let(nil, T.nilable(Integer))\nx = "a"\n',
  'x = T.let(nil, T.nilable(Integer))\nx = 1\nx.succ\n', note="bug runs clean (T.let only checks the initial value)")
P("t_let_ivar", "assert",
  "class A\n  def initialize = @x = T.let(nil, T.nilable(Integer))\n  def set = @x = \"a\"\nend\nA.new.set\n",
  "class A\n  def initialize = @x = T.let(nil, T.nilable(Integer))\n  def set = @x = 1\n  def get = @x\nend\nA.new.set\nA.new.get&.succ\n")
P("t_let_constant", "assert", 'X = T.let("a", Integer)\n', "X = T.let(1, Integer)\nX.succ\n")
P("t_let_cvar", "assert", "class A\n  @@c = T.let(\"a\", Integer)\nend\n", "class A\n  @@c = T.let(1, Integer)\n  def self.c = @@c.succ\nend\nA.c\n")
P("t_cast", "assert", 'T.cast(1, String).upcase\n', 'T.cast(send(:String, "a"), String).upcase\n')
P("t_must", "assert", "T.must(nil)\n", 'v = ENV.key?("NOPE_Q") ? nil : "a"\nT.must(v).upcase\n')
P("t_must_because", "assert", 'T.must_because(nil) { "why" }\n', 'T.must_because("a") { "why" }.upcase\n')
P("t_bind", "assert", '"x".instance_exec do\n  T.bind(self, Integer)\n  succ\nend\n',
  '"x".instance_exec do\n  T.bind(self, String)\n  upcase\nend\n', note="bug: T.bind is a runtime check -> raises")
P("t_unsafe", "assert", "T.unsafe(1).zork\n", "T.unsafe(1).succ\n")
P("t_assert_type", "assert", 'T.assert_type!(1, String)\n', 'T.assert_type!("a", String).upcase\n')
P("t_absurd_union", "assert",
  "class A\n  extend T::Sig\n  sig { params(x: T.any(Integer, String)).returns(Integer) }\n  def f(x)\n    case x\n    when Integer then 1\n    else T.absurd(x)\n    end\n  end\nend\nA.new.f(1)\n",
  "class A\n  extend T::Sig\n  sig { params(x: T.any(Integer, String)).returns(Integer) }\n  def f(x)\n    case x\n    when Integer then 1\n    when String then 2\n    else T.absurd(x)\n    end\n  end\nend\nA.new.f(1)\n",
  strip=False, note="bug runs clean: only Integer passed")
P("t_reveal_type", "assert", "T.reveal_type(1)\n", "1\n", strip=False)

# ---------------- Flow typing over INFERRED unions (no annotations) ----------------
U = 'v = ENV.key?("NOPE_Q") ? "a" : 1\n'      # runtime: 1
N = 'n = ENV.key?("NOPE_Q") ? "a" : nil\n'    # runtime: nil
FLOW_OK = {
    "is_a": U + "v.upcase if v.is_a?(String)\n",
    "kind_of": U + "v.upcase if v.kind_of?(String)\n",
    "instance_of": U + "v.upcase if v.instance_of?(String)\n",
    "is_a_early_return": "def f(v)\n  return 0 unless v.is_a?(String)\n  v.upcase\nend\n" + U + "f(v)\n",
    "is_a_ternary_else": U + "v.is_a?(Integer) ? v.succ : v.upcase\n",
    "case_when_class": U + "case v\nwhen String then v.upcase\nwhen Integer then v.succ\nend\n",
    "nil_q": N + "n.upcase unless n.nil?\n",
    "truthy": N + "n.upcase if n\n",
    "and_and": N + "n && n.upcase\n",
    "bang_bang_and": N + "!!n && n.upcase\n",
    "or_default": N + "(n || \"z\").upcase\n",
    "safe_nav": N + "n&.upcase\n",
    "early_raise": "def f(n)\n  raise \"x\" if n.nil?\n  n.upcase\nend\n" + N + "f(\"q\")\n",
    "next_in_loop": N + "[n].each do |e|\n  next unless e\n  e.upcase\nend\n",
    "assign_in_cond": "def g = ENV.key?(\"NOPE_Q\") ? \"a\" : nil\nif (m = g)\n  m.upcase\nend\n",
    # `def f = x if c` parses as `(def f = x) if c`: the method must be a block form.
    "ivar_narrow": "class A\n  def initialize = @n = ENV.key?(\"NOPE_Q\") ? \"a\" : nil\n  def f\n    @n.upcase if @n\n  end\nend\nA.new.f\n",
}
FLOW_BUG = {"is_a": U + "v.upcase\n", "nil_q": N + "n.upcase\n"}
for k, ok in FLOW_OK.items():
    P(f"flow_inferred_{k}", "flow", FLOW_BUG["is_a" if ok.startswith("v =") or "f(v)" in ok or "is_a" in k else "nil_q"], ok, strip=False)

# Same narrowings feeding a SIG param (literal-only contract) and a #: RBS param (inferred contract)
SIGF = "class K\n  extend T::Sig\n  sig { params(s: String).void }\n  def self.take(s); end\nend\n"
RBSF = "class K\n  #: (String) -> void\n  def self.take(s); end\nend\n"
FLOW_CALL_OK = {
    "is_a_early_return": "def f(v)\n  return unless v.is_a?(String)\n  K.take(v)\nend\n" + U + "f(v)\n",
    "is_a_ternary": U + "K.take(v.is_a?(String) ? v : v.to_s)\n",
    "and_and": N + "n && K.take(n)\n",
    "bang_bang": N + "!!n && K.take(n)\n",
    "assign_in_cond": "def g = ENV.key?(\"NOPE_Q\") ? \"a\" : nil\nif (m = g)\n  K.take(m)\nend\n",
    "unless_nil": N + "K.take(n) unless n.nil?\n",
    "case_when": U + "case v\nwhen String then K.take(v)\nend\n",
    # `v` is 1 at runtime, so a cast of `v` itself raises in the sig leg; cast a real String.
    "rbs_as_cast": U + "K.take(v.to_s #: as String\n)\n",
}
for k, ok in FLOW_CALL_OK.items():
    for kind, decl in (("sig", SIGF), ("rbs", RBSF)):
        cfg = "--dir=.\n--parser=prism\n--enable-experimental-rbs-comments\n" if kind == "rbs" else "--dir=.\n"
        P(f"flowcall_{kind}_{k}", "flowcall", decl + "K.take(1)\n", decl + ok, config=cfg,
          note="bug: literal 1 to String param")

# ---------------- RBS comments ----------------
RB = "--dir=.\n--parser=prism\n--enable-experimental-rbs-comments\n"
P("rbs_param", "rbs", "class A\n  #: (Integer) -> String\n  def f(x) = x.to_s\nend\nA.new.f(\"a\")\n",
  "class A\n  #: (Integer) -> String\n  def f(x) = x.to_s\nend\nA.new.f(1)\n", config=RB, note="bug runs clean: no runtime check")
P("rbs_param_inferred_var", "rbs", "class A\n  #: (Integer) -> String\n  def f(x) = x.to_s\nend\ns = \"a\"\nA.new.f(s)\n",
  "class A\n  #: (Integer) -> String\n  def f(x) = x.to_s\nend\ns = 1\nA.new.f(s)\n", config=RB)
P("rbs_return", "rbs", "class A\n  #: -> String\n  def f = 1\nend\nA.new.f\n",
  "class A\n  #: -> String\n  def f = \"1\"\nend\nA.new.f\n", config=RB)
P("rbs_types_consumer", "rbs", "class A\n  #: -> Integer\n  def f = send(:Integer, \"1\")\nend\nA.new.f.upcase\n",
  "class A\n  #: -> Integer\n  def f = send(:Integer, \"1\")\nend\nA.new.f.succ\n", config=RB)
P("rbs_attr", "rbs", "class A\n  attr_reader :x #: Integer\n  def initialize(v) = @x = v\nend\nA.new(1).x.upcase\n",
  "class A\n  attr_reader :x #: Integer\n  def initialize(v) = @x = v\nend\nA.new(1).x.succ\n", config=RB)
P("rbs_rbi_superclass_compat", "rbs",
  {"main.rb": "class K\n  #: (Base) -> void\n  def self.take(b); end\nend\nK.take(1)\n",
   "sorbet/rbi/shims/x.rbi": "# typed: true\nclass Base; end\nclass Sub < Base; end\n"},
  {"main.rb": "class K\n  #: (Base) -> void\n  def self.take(b); end\nend\nK.take(Sub.new)\n",
   "sorbet/rbi/shims/x.rbi": "# typed: true\nclass Base; end\nclass Sub < Base; end\n"},
  config=RB, mri=False)

# ---------------- Files / config / RBI ----------------
P("sigil_ignore", "files", "1.zork\n", "1.succ\n", sigil="ignore", strip=False)
P("sigil_false", "files", "1.zork\nNoSuchConst\n", "1.succ\n", sigil="false", strip=False)
P("sigil_strict_missing_sig", "files", "class A\n  def f(x) = x\nend\nA.new.f(1)\n",
  "class A\n  extend T::Sig\n  sig { params(x: Integer).returns(Integer) }\n  def f(x) = x\nend\nA.new.f(1)\n", sigil="strict", strip=False)
P("sigil_strict_ivar_tlet", "files", "class A\n  extend T::Sig\n  sig { void }\n  def initialize = @x = 1\nend\n",
  "class A\n  extend T::Sig\n  sig { void }\n  def initialize = @x = T.let(1, Integer)\nend\n", sigil="strict", strip=False)
P("sigil_strong_untyped", "files", "class A\n  extend T::Sig\n  sig { params(x: T.untyped).void }\n  def f(x) = x.foo\nend\n",
  "class A\n  extend T::Sig\n  sig { params(x: Integer).void }\n  def f(x) = x.succ\nend\nA.new.f(1)\n", sigil="strong", strip=False)
P("config_ignore_dir", "files",
  {"main.rb": "1.succ\n", "vendor/x.rb": "1.zork\n"}, {"main.rb": "1.succ\n", "vendor/x.rb": "1.succ\n"},
  config="--dir=.\n--ignore=vendor/\n", strip=False, note="sorbet skips vendor/; does ita?")
GEMRBI = "# typed: true\nmodule Foo\n  extend T::Sig\n  sig { params(x: Integer).returns(String) }\n  def self.bar(x); end\nend\n"
P("rbi_gem_unknown_method", "rbi", {"main.rb": "Foo.baz\n", "sorbet/rbi/gems/foo@1.0.rbi": GEMRBI},
  {"main.rb": "Foo.bar(1)\n", "sorbet/rbi/gems/foo@1.0.rbi": GEMRBI}, mri=False, strip=False)
P("rbi_gem_return_types_consumer", "rbi", {"main.rb": "Foo.bar(1).zork\n", "sorbet/rbi/gems/foo@1.0.rbi": GEMRBI},
  {"main.rb": "Foo.bar(1).upcase\n", "sorbet/rbi/gems/foo@1.0.rbi": GEMRBI}, mri=False, strip=False)
P("rbi_gem_param_contract", "rbi", {"main.rb": 'Foo.bar("a")\n', "sorbet/rbi/gems/foo@1.0.rbi": GEMRBI},
  {"main.rb": "Foo.bar(1)\n", "sorbet/rbi/gems/foo@1.0.rbi": GEMRBI}, mri=False, strip=False)
DSLRBI = "# typed: true\nclass User\n  extend T::Sig\n  sig { returns(String) }\n  def name; end\n  sig { returns(T.nilable(Integer)) }\n  def age; end\n  sig { returns(T.untyped) }\n  def self.active; end\nend\n"
USRC = "class Model\n  def self.method_missing(*) = nil\nend\nclass User < Model\nend\n"
P("rbi_dsl_columns", "rbi", {"main.rb": USRC + "User.new.nme\n", "sorbet/rbi/dsl/user.rbi": DSLRBI},
  {"main.rb": USRC + "User.new.name.upcase\nUser.new.age&.succ\nUser.active\n", "sorbet/rbi/dsl/user.rbi": DSLRBI},
  mri=False, note="ok_s shows itaruby without the DSL RBI")
P("rbi_dsl_column_type", "rbi", {"main.rb": USRC + "User.new.name.zork\n", "sorbet/rbi/dsl/user.rbi": DSLRBI},
  {"main.rb": USRC + "User.new.name.upcase\n", "sorbet/rbi/dsl/user.rbi": DSLRBI}, mri=False)
SHIM = "# typed: true\nclass String\n  def blank?; end\nend\n"
P("rbi_shim_core_ext", "rbi", {"main.rb": '"a".blankk?\n', "sorbet/rbi/shims/core.rbi": SHIM},
  {"main.rb": '"a".blank?\n', "sorbet/rbi/shims/core.rbi": SHIM}, mri=False)
P("rbi_shim_project_method", "rbi",
  {"main.rb": "class A\n  def self.dyn(n) = define_method(n) { 1 }\n  dyn(:hid)\nend\nA.new.hdi\n",
   "sorbet/rbi/shims/a.rbi": "# typed: true\nclass A\n  def hid; end\nend\n"},
  {"main.rb": "class A\n  def self.dyn(n) = define_method(n) { 1 }\n  dyn(:hid)\nend\nA.new.hid\n",
   "sorbet/rbi/shims/a.rbi": "# typed: true\nclass A\n  def hid; end\nend\n"})
P("rbi_todo_const", "rbi", {"main.rb": "Missing::Konst\n", "sorbet/rbi/todo.rbi": "# typed: false\nmodule Missing::Const; end\n"},
  {"main.rb": "Missing::Const\n", "sorbet/rbi/todo.rbi": "# typed: false\nmodule Missing::Const; end\n"}, mri=False)
P("rbi_hidden_definitions", "rbi",
  {"main.rb": "class A; end\nA.new.hidx\n", "sorbet/rbi/hidden-definitions/hidden.rbi": "# typed: true\nclass A\n  def hid; end\nend\n"},
  {"main.rb": "class A; end\nA.new.hid\n", "sorbet/rbi/hidden-definitions/hidden.rbi": "# typed: true\nclass A\n  def hid; end\nend\n"},
  mri=False)
P("rbi_annotations", "rbi",
  {"main.rb": "Foo.bar(1).zork\n", "sorbet/rbi/annotations/foo.rbi": GEMRBI},
  {"main.rb": "Foo.bar(1).upcase\n", "sorbet/rbi/annotations/foo.rbi": GEMRBI}, mri=False)

# ---------------- Sorbet error classes not covered above ----------------
P("err_7003_no_method", "errors", "1.zork\n", "1.succ\n", strip=False)
P("err_5002_unresolved_const", "errors", "NoSuch::Konst\n", "Integer\n", strip=False)
P("err_7006_dead_code", "errors", "def f\n  return 1\n  2\nend\nf\n", "def f = 1\nf\n", strip=False)
P("err_7034_unneeded_safe_nav", "errors", '"a"&.upcase\n', '"a".upcase\n', strip=False)
P("err_7019_7026", "errors",
  "class A\n  extend T::Sig\n  sig { params(x: Integer).returns(Integer) }\n  def f(x)\n    if x.is_a?(Integer)\n      1\n    else\n      x.zork\n    end\n  end\nend\nA.new.f(1)\n",
  "class A\n  extend T::Sig\n  sig { params(x: Integer).returns(Integer) }\n  def f(x) = x\nend\nA.new.f(1)\n", strip=False,
  note="unreachable branch after exhaustive is_a?")
P("err_arity_core", "errors", "1.succ(2)\n", "1.succ\n", strip=False)
P("err_sig_param_name_mismatch", "errors",
  cls("  sig { params(y: Integer).void }\n  def f(x); end", "A.new.f(1)"),
  cls("  sig { params(x: Integer).void }\n  def f(x); end", "A.new.f(1)"), strip=False)
P("err_sig_unknown_type", "errors",
  cls("  sig { params(x: NoSuchType).void }\n  def f(x); end", "A.new.f(1)"),
  cls("  sig { params(x: Integer).void }\n  def f(x); end", "A.new.f(1)"), strip=False)

# ---------------- round 2 ----------------
TCONSTS = ["T::Sig", "T::Sig::WithoutRuntime", "T::Helpers", "T::Generic", "T::Struct", "T::ImmutableStruct",
           "T::InexactStruct", "T::Enum", "T::Props", "T::Props::Serializable", "T::Props::Constructor",
           "T::Boolean", "T::Array", "T::Hash", "T::Set", "T::Range", "T::Class", "T::Module", "T::Enumerable",
           "T::Enumerator", "T::Enumerator::Lazy", "T::Enumerator::Chain", "T::Utils", "T::Types::Base",
           "T::Types::Simple", "T::Private", "T::Configuration",
           "T::Props::CustomType"]
# Not defined by sorbet-runtime 0.6.13437 (MRI raises NameError; measured 2026-12-22),
# so E0104 on them is a true positive: each is a bug-side probe.
TCONSTS_ABSENT = ["T::NonForcingConstants", "T::Struct::ActsAsComparable", "T::InterfaceWrapper"]
for c in TCONSTS_ABSENT:
    P("tconst_absent_" + c.replace("::", "_"), "tconst", f"{c}\n", "T::Sig\n", strip=False)
for c in TCONSTS:
    P("tconst_" + c.replace("::", "_"), "tconst", f"{c}::NoSuchThing\n", f"{c}\n", strip=False)
LOCAL_FLOW = {
    "local_is_a_early_return": "def f\n  v = ENV.key?(\"NOPE_Q\") ? \"a\" : 1\n  return unless v.is_a?(String)\n  K.take(v)\nend\nf\n",
    "local_unless_return_nil": "def f\n  n = ENV.key?(\"NOPE_Q\") ? \"a\" : nil\n  return if n.nil?\n  K.take(n)\nend\nf\n",
    "local_ternary_else": "v = ENV.key?(\"NOPE_Q\") ? [\"a\"] : \"b\"\nK.take(v.is_a?(Array) ? v.first.to_s : v)\n",
    "local_if_truthy": N + "K.take(n) if n\n",
    "local_or_default": N + "K.take(n || \"z\")\n",
    "local_early_raise": "def f\n  n = ENV.key?(\"NOPE_Q\") ? \"a\" : nil\n  raise \"x\" unless n\n  K.take(n)\nend\nbegin; f; rescue; end\n",
    "local_case_in": U + "case v\nin String then K.take(v)\nelse nil\nend\n",
}
for k, ok in LOCAL_FLOW.items():
    for kind, decl in (("sig", SIGF), ("rbs", RBSF)):
        cfg = "--dir=.\n--parser=prism\n--enable-experimental-rbs-comments\n" if kind == "rbs" else "--dir=.\n"
        P(f"flowcall_{kind}_{k}", "flowcall", decl + "K.take(1)\n", decl + ok, config=cfg, note="bug: literal 1 to String param")
P("sig_do_block_form", "sig",
  "class A\n  extend T::Sig\n  sig do\n    params(x: Integer).returns(String)\n  end\n  def f(x) = x.to_s\nend\nA.new.f(\"a\")\n",
  "class A\n  extend T::Sig\n  sig do\n    params(x: Integer).returns(String)\n  end\n  def f(x) = x.to_s\nend\nA.new.f(1)\n", strip=False)
P("sig_abstract_empty_body", "helpers",
  "module I\n  extend T::Sig\n  extend T::Helpers\n  abstract!\n  sig { abstract.returns(String) }\n  def m; end\nend\nclass C\n  include I\nend\nC.new.m\n",
  "module I\n  extend T::Sig\n  extend T::Helpers\n  abstract!\n  sig { abstract.returns(String) }\n  def m; end\nend\nclass C\n  extend T::Sig\n  include I\n  sig { override.returns(String) }\n  def m = \"x\"\nend\nC.new.m\n")
P("sig_abstract_empty_body_noext", "helpers",
  "class B\n  extend T::Sig\n  sig { overridable.returns(String) }\n  def m = 1\nend\n",
  "class B\n  extend T::Sig\n  sig { abstract.returns(String) }\n  def m; end\nend\nclass C < B\n  def m = \"x\"\nend\nC.new.m\n", note="ok: abstract sig without abstract! helper")
P("sig_mixin_contract", "sig",
  "module M\n  extend T::Sig\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nclass A\n  include M\nend\nA.new.f(\"a\")\n",
  "module M\n  extend T::Sig\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nclass A\n  include M\nend\nA.new.f(1)\n")
HIER = [("Numeric", "1"), ("Comparable", "1"), ("Object", "nil"), ("BasicObject", "1"), ("Kernel", '"a"'),
        ("T.any(Symbol, String)", ":a"), ("T::Hash[Symbol, T.untyped]", "{}"), ("T::Array[String]", "[]"),
        ("Proc", "-> { 1 }"), ("Regexp", "/a/"), ("Float", "1.0"), ("Rational", "1r"), ("Complex", "1i"),
        ("T.nilable(T::Array[Integer])", "nil"), ("Exception", 'StandardError.new("x")'), ("Range", "(1..2)"),
        ("T::Range[Integer]", "(1..2)"), ("Symbol", ':"a#{1}"'), ("String", '"#{1}"'), ("T.anything", "1"),
        ("T.untyped", "1"), ("T::Boolean", "false"), ("Integer", "-1"), ("T.class_of(String)", "String"),
        ("Module", "Kernel"), ("Class", "String"), ("Enumerable", "[1]"), ("Hash", "{a: 1}")]
for i, (ty, val) in enumerate(HIER):
    body = f"  sig {{ params(x: {ty}).returns({ty}) }}\n  def f(x) = x\n  sig {{ returns({ty}) }}\n  def g = {val}"
    P(f"hier_{i:02d}", "hier", cls(body, "A.new.f(:__bad_never_used__) if false"), cls(body, f"A.new.f({val})\nA.new.g"),
      note=f"{ty} <- {val}")
P("module_include_tsig", "sig",
  "class Module\n  include T::Sig\nend\nclass A\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nA.new.f(\"a\")\n",
  "class Module\n  include T::Sig\nend\nclass A\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nA.new.f(1)\n", strip=False)
P("sig_without_extend", "sig",
  "class A\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nA.new.f(1)\n",
  "class A\n  extend T::Sig\n  sig { params(x: Integer).void }\n  def f(x); end\nend\nA.new.f(1)\n", strip=False)
P("rbs_attr_above", "rbs", "class A\n  #: Integer\n  attr_reader :x\n  def initialize(v) = @x = v\nend\nA.new(1).x.upcase\n",
  "class A\n  #: Integer\n  attr_reader :x\n  def initialize(v) = @x = v\nend\nA.new(1).x.succ\n", config=RB)
P("rbs_attr_sig_style", "rbs", "class A\n  #: -> Integer\n  attr_reader :x\n  def initialize(v) = @x = v\nend\nA.new(1).x.upcase\n",
  "class A\n  #: -> Integer\n  attr_reader :x\n  def initialize(v) = @x = v\nend\nA.new(1).x.succ\n", config=RB)
