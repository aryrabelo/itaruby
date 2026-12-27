# typed: true
# frozen_string_literal: true

# Fixture of mutate.rb: runs clean as written. selftest.sh plants EVERY
# candidate mutant and demands that Ruby raises on each one; lines marked
# `# never` must yield no candidate of the family they name.
require "pathname"

class NilClass
  def shop_blank = true
end

module Shop
  SHOP_RATE = 3

  class Cart
    def shop_price(item, tax)
      item.size + tax
    end

    def shop_label(text = "none")
      text.upcase
    end

    def shop_owner; end

    def shop_total(first) = first

    def shop_any(*items) = items

    def shop_quiet
      shop_price("tea", 1) # never: rescued
    rescue ArgumentError, NameError
      0
    end
  end

  class Basket
    def shop_total(first, second) = first + second
  end
end

cart = Shop::Cart.new
cart.shop_price("tea", Shop::SHOP_RATE)
cart.shop_label("tea")
cart.shop_owner&.length
cart.shop_owner&.to_s # never: nil_guard
cart.shop_owner&.shop_blank # never: nil_guard
cart.shop_total(1) # never: arg_drop arg_extra
cart.shop_any(1) # never: arg_drop arg_extra
cart.shop_quiet
"a-b".split("-")
Pathname("a").join("b")
[1, 2].include?("x") # never: literal_core
