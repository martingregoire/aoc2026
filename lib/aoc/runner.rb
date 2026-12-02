# frozen_string_literal: true

require "stringio"

module AoC
  # status is one of :ok, :error, :not_implemented
  Result = Data.define(:status, :value, :seconds, :output, :error)

  # Runs one part of a day and captures its answer, timing and any printed output.
  module Runner
    def self.run(day, part, example:)
      input = day.input(example:)
      unless input
        path = day.input_path(example:).delete_prefix("#{ROOT}/")
        return Result.new(status: :error, value: nil, seconds: 0, output: "", error: "missing #{path}")
      end

      output = StringIO.new
      stdout, stderr = $stdout, $stderr
      $stdout = $stderr = output
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        value = day.solution_class.new(input).public_send(:"part#{part}")
        Result.new(status: :ok, value:, seconds: elapsed(started), output: output.string, error: nil)
      rescue NotImplementedError
        Result.new(status: :not_implemented, value: nil, seconds: 0, output: output.string, error: nil)
      rescue StandardError, ScriptError, Interrupt => e
        trace = e.backtrace&.find { it.start_with?(ROOT) }&.delete_prefix("#{ROOT}/")
        error = [e.message.lines.first&.chomp, e.class, trace].compact.join(" | ")
        Result.new(status: :error, value: nil, seconds: elapsed(started), output: output.string, error:)
      ensure
        $stdout, $stderr = stdout, stderr
      end
    end

    def self.elapsed(started)
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    end
  end
end
