# `net-smtp` owns `Net::SMTP` only: a project class of its own under `Net`
# stays checked. MRI: `undefined method 'grg_mispelled' for an instance of
# Net::GrgProbe`.
module Net
  class GrgProbe
    def secure?
      grg_mispelled()
    end
  end
end
