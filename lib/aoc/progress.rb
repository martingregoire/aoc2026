# frozen_string_literal: true

require "json"

module AoC
  # Which parts were submitted to AoC and accepted, with the accepted answer,
  # saved in progress.json, e.g. { "1": { "1": "1234", "2": "5678" } }.
  class Progress
    PATH = File.join(ROOT, "progress.json")

    def initialize(path = PATH)
      @path = path
      json = File.exist?(path) ? JSON.parse(File.read(path)) : {}
      @answers = json.to_h { |day, parts| [day.to_i, parts.transform_keys(&:to_i)] }
    end

    def answer(day, part) = @answers.dig(day, part)
    def done?(day, part) = !answer(day, part).nil?
    def day_done?(day) = done?(day, 1) && done?(day, 2)
    def count = @answers.values.sum(&:size)

    def mark!(day, part, answer)
      (@answers[day] ||= {})[part] = answer.to_s
      save
    end

    def unmark!(day, part)
      @answers[day]&.delete(part)
      @answers.delete(day) if @answers[day]&.empty?
      save
    end

    private

    def save
      json = @answers.sort.to_h { |day, parts| [day, parts.sort.to_h] }
      tmp = "#{@path}.tmp"
      File.write(tmp, "#{JSON.pretty_generate(json)}\n")
      File.rename(tmp, @path) # atomic, so a crash can't leave a half-written file
    end
  end
end
