# frozen_string_literal: true

# A second file that only nests a class says nothing about `Person`.
class Person
  class Address
  end
end

Person.where({ id: 1 })
