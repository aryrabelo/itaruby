# zammad's shape (`lib/core_ext/net/smtp.rb:2-47`): the project reopens
# `Net::SMTP` and calls the gem's own private helpers. `net-smtp` names the
# exact path `Net::SMTP`, never the whole `Net` namespace.
module Net
  class SMTP
    def do_start(authtype, user, secret)
      check_auth_args authtype, user, secret
    end
  end
end
