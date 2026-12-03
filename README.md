# Advent of Code 2026

https://adventofcode.com/2026/

## Requirements

Ruby, see [mise.toml](mise.toml).

## Installation

```shell
bundle install
```

## Usage

```shell
bin/aoc
```

Opens a full-screen terminal UI (built with [curses](https://github.com/ruby/curses)).

## Demo

<img width="1280" height="780" alt="image" src="https://github.com/user-attachments/assets/8184b7f7-1f18-4945-85db-173dfee35160" />

## Shortcuts

| Key           | Action                                     |
| ------------- | ------------------------------------------ |
| `↑` `↓`       | select a day                               |
| `1` / `2`     | run part 1 / part 2                        |
| `w`           | watch mode: rerun the day's last run part whenever its solution file is saved; `w`, `1` or `2` stops it |
| `c`           | copy the answer of the last run part       |
| `d`           | mark the last run part as done (saves its answer) / unmark it |
| `PgUp` `PgDn` | scroll the output (`Home` / `End`: top / bottom) |
| `e`           | switch between example and real input      |
| `i`           | paste the input for the selected day/mode  |
| `n`           | create a solution file from the template   |
| `Ctrl-C`      | abort a running solution (quits when idle) |
| `q`           | quit                                       |

Solution files are reloaded on every run, so keep the TUI open while editing.
Anything a solution prints (`puts`, `p`) is shown in the output pane.

## Layout

- `days/dayNN.rb` – solution for day NN: a `DayNN < AoC::Solution` class with
  `part1` and `part2` methods, which can use `input` (string) and `lines` (array)
- `progress.json` – parts marked as done (`d`) with their accepted answers (not committed);
  a later real-input run that gives a different answer is flagged with `≠`
- `inputs/dayNN.txt` – your puzzle input (not committed)
- `inputs/dayNN.example.txt` – the example input from the puzzle text (not committed)
- `lib/aoc/` – the TUI (`tui.rb`), runner, and day/solution plumbing
