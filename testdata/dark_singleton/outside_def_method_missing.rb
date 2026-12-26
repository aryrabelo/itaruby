# Issue #6: `def Fqm.method_missing` written outside the class answers every
# name on the class object, and on a subclass's, but none on an instance.
# MRI runs both class-level calls; the last line raises NoMethodError.
class Fqm
end

class FqmChild < Fqm
end

def Fqm.method_missing(name, *args) = name
def Fqm.respond_to_missing?(*) = true

Fqm.anything
FqmChild.anything
Fqm.new.anything
