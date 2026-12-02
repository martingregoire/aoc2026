# frozen_string_literal: true

class Day01 < AoC::Solution
  def part1
    ids = most_common_ids(3)
    puts "three most common ids: #{ids}"
    ids.reduce(1, :*)
  end

  def part2
    ids = least_common_ids(3)
    puts "three least common ids: #{ids}"
    ids.reduce(1, :*)
  end

  private

  def ids
    @ids ||= lines.map(&:to_i)
  end

  # returns a hash: { id => count }
  def id_counts
    Hash.new { 0 }
        .tap do |result|
      ids.each { result[it] += 1 }
    end
  end

  def most_common_ids(count)
    take_sorted_ids(count, :desc)
  end

  def least_common_ids(count)
    take_sorted_ids(count, :asc)
  end

  def take_sorted_ids(count, order = :asc)
    id_counts.sort_by { |key, value| order == :asc ? value : -value }
             .map(&:first)
             .take(count)
  end
end
