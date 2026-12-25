# Issue #6, FP-C: one outside def is the only body under its name, so its
# arity and return type are proven. MRI raises on each of the last two
# lines (ArgumentError, NoMethodError).
class Fpo
end

def Fpo.one(a) = a
def Fpo.made = Fpo.new

p Fpo.one
p Fpo.made.zork
