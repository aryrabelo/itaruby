# frozen_string_literal: true

class Record
  def self.where(params) = params
end

class Person < Record
end

Person.where({ id: 1 })
