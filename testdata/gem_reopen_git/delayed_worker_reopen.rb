# zammad's shape (`config/initializers/delayed_worker_stop.rb:6-11`): the
# project reopens `Delayed::Worker` to add one method, then calls what the
# gem defines on it. Silent when the lock names `delayed_job` (here from a
# `GIT` section, as zammad locks it); a closed project class, accused at
# both calls, when it does not. MRI with delayed_job loaded: both exist.
# MRI without it: `NoMethodError` on both.
module Delayed
  class Worker
    def stop?
      false
    end
  end
end

Delayed::Worker.reset
Delayed::Worker.new.work_off
