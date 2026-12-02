# frozen_string_literal: true

module AoC
  # One puzzle day: where its solution and inputs live, and how to load them.
  class Day
    TEMPLATE = <<~RUBY
      # frozen_string_literal: true

      class %<class_name>s < AoC::Solution
        def part1
          lines.size # TODO
        end

        def part2
          raise NotImplementedError
        end
      end
    RUBY

    attr_reader :number

    def initialize(number)
      @number = number
    end

    def id = format("day%02d", number)
    def class_name = format("Day%02d", number)

    def solution_path = File.join(ROOT, "days", "#{id}.rb")
    def solution? = File.exist?(solution_path)

    def input_path(example:)
      File.join(ROOT, "inputs", example ? "#{id}.example.txt" : "#{id}.txt")
    end

    def input(example:)
      path = input_path(example:)
      File.read(path) if File.exist?(path)
    end

    def save_input!(text, example:)
      File.write(input_path(example:), text)
    end

    # Loads the solution file fresh, so edits are picked up without restarting.
    def solution_class
      Object.send(:remove_const, class_name) if Object.const_defined?(class_name, false)
      load solution_path
      Object.const_get(class_name)
    end

    def create_solution!
      return false if solution?

      File.write(solution_path, format(TEMPLATE, year: YEAR, number:, class_name:))
      true
    end
  end
end
