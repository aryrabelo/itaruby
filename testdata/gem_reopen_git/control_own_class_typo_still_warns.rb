# A project-only class next to locked gems stays checked.
class GrgOwnWorker
  def stop?
    false
  end
end

GrgOwnWorker.new.stopp?
