# frozen_string_literal: true

module AoC
  YEAR = 2026
  DAYS = 1..12
  ROOT = File.expand_path("..", __dir__)
end

require_relative "aoc/solution"
require_relative "aoc/day"
require_relative "aoc/progress"
require_relative "aoc/runner"
require_relative "aoc/tui"
