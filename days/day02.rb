# frozen_string_literal: true

class Day02 < AoC::Solution
  WAYPOINT_PATTERN = 'roygbv'.freeze
  STARTING_WAYPOINT = 'r'.freeze

  def part1
    waypoint = STARTING_WAYPOINT

    chars.reduce(0) do |sum, char|
      distance = waypoint_travel_distance_map[[waypoint, char]]
      waypoint = char
      sum + distance
    end
  end

  def part2
    waypoint = STARTING_WAYPOINT

    # builds a hash of the remaining waypoints and their counts
    # example for the chars `rybryb`: 
    # {"r" => 2, "y" => 2, "b" => 2}
    left_instructions = chars.group_by(&:itself).transform_values(&:size)

    sum = 0

    # we pick the best candidate and reduce the count by 1;
    # if the count reaches 0, we remove the key, so at the
    # end the hash will be empty
    until left_instructions.empty?
      best_distance = 0
      best_candidate = nil

      left_instructions.keys.each do |candidate|
        distance = waypoint_travel_distance_map[[waypoint, candidate]]
        if distance > best_distance
          best_distance = distance
          best_candidate = candidate
        end
      end

      # best candidate found: advance the robot, track the distance,
      # reduce the count
      waypoint = best_candidate
      sum += best_distance
      left_instructions[best_candidate] -= 1
      left_instructions.delete(best_candidate) if left_instructions[best_candidate].zero?
    end

    sum
  end

  # returns a hash of travel distances from A to B:
  # { [A, B] => distance }
  def waypoint_travel_distance_map
    @waypoint_travel_distance_map ||= begin
      concatenated_waypoints = WAYPOINT_PATTERN + WAYPOINT_PATTERN
      
      # built by iterating twice over the pattern, and using the
      # array indices as travel distances
      {}.tap do |result|
        WAYPOINT_PATTERN.size.times do |i|
          current_waypoint = WAYPOINT_PATTERN[i]
          WAYPOINT_PATTERN.size.times do |j|
            next_waypoint = concatenated_waypoints[i+j]
            result[[current_waypoint, next_waypoint]] =
              # traveling to the same waypoint has a constant distance
              current_waypoint == next_waypoint ? WAYPOINT_PATTERN.size : j
          end
        end
      end
    end
  end
end