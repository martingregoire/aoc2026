# frozen_string_literal: true

module AoC
  # Base class for a day's solution. Subclasses override part1 and part2.
  class Solution
    attr_reader :input

    def initialize(input)
      @input = input
    end

    def lines
      @lines ||= input.lines(chomp: true)
    end

    def chars
      @chars ||= input.chomp.chars
    end

    def part1
      raise NotImplementedError
    end

    def part2
      raise NotImplementedError
    end
  end
end
