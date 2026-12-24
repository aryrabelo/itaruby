# `message_bus` is `MessageBus`. The project's own `Message::Bus` spells the
# same letters across a `::` and is not that gem's constant.
module Message
  class Bus
    def deliver
      grg_mispelled()
    end
  end
end
