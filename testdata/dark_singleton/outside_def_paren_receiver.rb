# Issue #6: a parenthesized constant path names the same receiver as the
# bare one, so the def keeps its arity. MRI runs the first two calls and
# raises on each of the others (ArgumentError, then NoMethodError three
# times): `(FqpHost::Fqp.new)` is another expression, one object, never the
# class.
module FqpHost
  class Fqp
  end
end

def (FqpHost::Fqp).one(a) = a
def ((FqpHost::Fqp)).two = 2
def (FqpHost::Fqp.new).three = 3

FqpHost::Fqp.one(1)
FqpHost::Fqp.two
FqpHost::Fqp.one
FqpHost::Fqp.three
FqpHost::Fqp.four
FqpHost::Fqp.new.two
