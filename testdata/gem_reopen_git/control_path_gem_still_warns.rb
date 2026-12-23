# A `PATH` gem's source lives in the project: its namespace is project
# code, and a typo in it stays an error.
module GrgEngine
  class Mount
    def call
      grg_mispelled()
    end
  end
end
