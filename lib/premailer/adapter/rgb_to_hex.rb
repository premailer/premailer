# frozen_string_literal: true
# RGB helper for adapters, currently only nokogiri supported

module AdapterHelper
  module RgbToHex
    def to_hex(str)
      value = str.end_with?('%') ? str.to_f * 255 / 100 : str.to_f
      value.clamp(0, 255).round.to_s(16).rjust(2, '0').upcase
    end

    def rgb?(color)
      pattern = %r{
      rgb
      \(\s*                    # literal open, with optional whitespace
      (-?\d+(?:\.\d+)?%?)      # capture a number or percentage
      (?:\s*,\s*|\s+)          # comma or whitespace
      (-?\d+(?:\.\d+)?%?)      # capture a number or percentage
      (?:\s*,\s*|\s+)          # comma or whitespacee
      (-?\d+(?:\.\d+)?%?)      # capture a number or percentage
      \s*(?:/\s*\d*\.?\d*%?)? # optional alpha modifier
      \s*\)                    # literal close, with optional whitespace
      }x

      pattern.match(color)
    end

    def ensure_hex(color)
      match_data = rgb?(color)
      if match_data
        "#{to_hex(match_data[1])}#{to_hex(match_data[2])}#{to_hex(match_data[3])}"
      else
        color
      end
    end
  end
end
