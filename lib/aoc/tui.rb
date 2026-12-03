# frozen_string_literal: true

require "curses"

module AoC
  # Full-screen curses interface:
  #
  #   header  ── title, number of done parts and current input mode
  #   list    ── days, with a marker per part (✓ done, • ran, ! failed)
  #   detail  ── paths, answers, timings and captured output of the selected day
  #   status  ── key help or the last message
  class TUI
    LIST_WIDTH = 15
    MIN_HEIGHT = 10
    MIN_WIDTH = 50
    HELP = "↑↓ day  1/2 run  w watch  c copy  d done  e example/real  i paste  n new  q quit"
    CHECK = "✓"
    WATCH_INTERVAL = 250 # ms between checks of the watched solution file
    OUTPUT_TOP = 9 # row of the output pane's divider in the detail window
    SCROLL_KEYS = [Curses::KEY_PPAGE, Curses::KEY_NPAGE, Curses::KEY_HOME, Curses::KEY_END].freeze
    # Bracketed paste: the terminal wraps pasted text in these markers once enabled.
    PASTE_ON = "\e[?2004h"
    PASTE_OFF = "\e[?2004l"
    PASTE_START = "\e[200~"
    PASTE_END = "\e[201~"
    CTRL_D = "\x04"
    ENTER = ["\n", "\r", 10, 13, Curses::KEY_ENTER].freeze # getch gives Enter as an Integer
    COLORS = { title: 1, cursor: 2, ok: 3, error: 4, bar: 5 }.freeze

    include Curses

    def initialize
      @days = DAYS.map { Day.new(it) }
      @index = @days.rindex(&:solution?) || 0
      @example = true
      @results = {} # [day number, part, example?] => Result
      @last_run = nil # key into @results of the most recently run part
      @progress = Progress.new
      @scroll = 0 # output lines scrolled up from the bottom; 0 follows the end
      @last_part = {} # day number => part last run for that day
      @watch = nil # { day:, part:, mtime: } while watch mode is on
      @message = nil
      @overlay = nil # lines shown in the detail pane instead of the day's details
      @windows = []
    end

    def run
      init_screen
      setup
      draw
      loop do
        self.timeout = @watch ? WATCH_INTERVAL : -1 # in watch mode, wake up to poll the file
        key = stdscr.getch
        if key.nil? # timed out
          next unless check_watch
        elsif handle(key) == :quit
          break
        end
        draw
      end
    ensure
      @windows.each(&:close)
      close_screen
    end

    private

    # --- setup ------------------------------------------------------------

    def setup
      cbreak
      noecho
      self.ESCDELAY = 25 # ms to wait after Esc for an escape sequence (default: 1 s)
      curs_set(0)
      stdscr.keypad(true)
      start_color
      use_default_colors
      init_pair(COLORS[:title], COLOR_CYAN, -1)
      init_pair(COLORS[:cursor], COLOR_BLACK, COLOR_GREEN)
      init_pair(COLORS[:ok], COLOR_GREEN, -1)
      init_pair(COLORS[:error], COLOR_RED, -1)
      init_pair(COLORS[:bar], COLOR_BLACK, COLOR_CYAN)
      refresh # stdscr must be refreshed once, or its first getch blanks the windows
      layout
    end

    # (Re)creates the windows for the current terminal size; called again on resize.
    def layout
      @windows.each(&:close)
      @windows = []
      return if too_small?

      h, w = lines, cols
      @header = Window.new(1, w, 0, 0)
      @list = Window.new(h - 2, LIST_WIDTH, 1, 0)
      @detail = Window.new(h - 2, w - LIST_WIDTH, 1, LIST_WIDTH)
      @status = Window.new(1, w, h - 1, 0)
      @windows = [@header, @list, @detail, @status]
    end

    def too_small? = lines < MIN_HEIGHT || cols < MIN_WIDTH

    # --- input --------------------------------------------------------------

    def handle(key)
      @message = nil
      # Anything that changes what's in the output pane jumps back to its end.
      @scroll = 0 unless [*SCROLL_KEYS, KEY_RESIZE, "c", "d"].include?(key)
      case key
      when "q", "Q" then return :quit
      when KEY_UP then @index = (@index - 1) % @days.size
      when KEY_DOWN then @index = (@index + 1) % @days.size
      when "1", "2"
        watching = stop_watch
        run_part(key.to_i)
        @message = "Stopped watching" if watching
      when "w" then stop_watch ? @message = "Stopped watching" : start_watch
      when "c" then copy_answer
      when "d" then toggle_done
      when "e" then @example = !@example
      when "n" then create_solution
      when "i" then paste_input
      when *SCROLL_KEYS then scroll_output(key)
      when KEY_RESIZE then layout
      end
      nil
    end

    def scroll_output(key)
      page = [output_height - 1, 1].max
      @scroll = case key
                when KEY_PPAGE then @scroll + page
                when KEY_NPAGE then @scroll - page
                when KEY_HOME then max_scroll
                when KEY_END then 0
                end.clamp(0, max_scroll)
    end

    def day = @days[@index]

    def run_part(part, target = day)
      unless target.solution?
        @message = "No solution yet for day #{target.number}, press n to create one"
        return
      end

      @message = "Running day #{target.number} part #{part}… (Ctrl-C to abort)"
      draw
      result = Runner.run(target, part, example: @example)
      @last_run = [target.number, part, @example]
      @last_part[target.number] = part
      @results[@last_run] = result
      @message = nil
    end

    # --- watch mode -----------------------------------------------------------

    # Reruns a part whenever its solution file is saved. Polls the file's mtime
    # (no inotify gem needed), which also copes with editors that save by
    # writing a new file and renaming it over the old one.
    def start_watch
      return @message = "No solution yet for day #{day.number}, press n to create one" unless day.solution?

      part = @last_part.fetch(day.number, 1)
      @watch = { day:, part:, mtime: mtime(day) }
      @message = "Watching #{relative(day.solution_path)}: saving it runs part #{part}. w, 1 or 2 stops"
    end

    # Returns whether watch mode was on.
    def stop_watch
      watching = !@watch.nil?
      @watch = nil
      watching
    end

    # Runs the watched part if its file changed; returns whether it did.
    def check_watch
      return false unless @watch

      current = mtime(@watch[:day])
      return false if current.nil? || current == @watch[:mtime]

      @watch[:mtime] = current
      @scroll = 0
      run_part(@watch[:part], @watch[:day])
      @message = "#{relative(@watch[:day].solution_path)} changed at #{Time.now.strftime("%H:%M:%S")}, " \
                 "ran part #{@watch[:part]}"
      true
    end

    def mtime(day)
      File.mtime(day.solution_path)
    rescue SystemCallError # e.g. briefly missing while an editor saves
      nil
    end

    def create_solution
      path = relative(day.solution_path)
      @message = day.create_solution! ? "Created #{path}" : "#{path} already exists"
    end

    # --- pasting input -------------------------------------------------------

    # Curses can't read the clipboard; instead the terminal "types" pasted text into
    # the app. Bracketed paste mode marks where that text starts and ends.
    def paste_input
      path = relative(day.input_path(example: @example))
      @overlay = [
        "Paste the #{input_kind} input for day #{day.number} now (e.g. Ctrl-Shift-V).",
        "",
        "It will be saved to #{path}.",
        "",
        "Esc cancels. If nothing happens after pasting, your terminal doesn't",
        "support bracketed paste: press Ctrl-D to finish instead.",
      ]
      draw
      text = read_paste
      return @message = "Paste cancelled" unless text

      text = text.gsub("\r\n", "\n").tr("\r", "\n").sub(/\n*\z/, "\n")
      return @message = "Nothing was pasted" if text.strip.empty?

      confirm_paste(text, path)
    rescue Interrupt
      @message = "Paste cancelled"
    ensure
      @overlay = nil
      layout # a resize during the paste was swallowed, so lay out again
    end

    # Reads raw characters until the paste-end marker, Ctrl-D, or a lone Esc (nil).
    def read_paste
      STDOUT.write(PASTE_ON)
      STDOUT.flush
      stdscr.keypad(false) # raw bytes, so the paste markers aren't turned into keys
      buffer = +""
      loop do
        char = stdscr.get_char
        next unless char.is_a?(String)
        break if char == CTRL_D

        if char == "\e"
          self.timeout = 50 # an escape sequence arrives at once; a lone Esc doesn't
          following = stdscr.get_char
          self.timeout = -1
          return unless following

          char += following.to_s
        end
        buffer << char
        break if buffer.end_with?(PASTE_END)
      end
      buffer.delete_prefix(PASTE_START).delete_suffix(PASTE_END)
    ensure
      self.timeout = -1
      stdscr.keypad(true)
      STDOUT.write(PASTE_OFF)
      STDOUT.flush
    end

    def confirm_paste(text, path)
      pasted = text.lines(chomp: true)
      existing = day.input(example: @example)
      @overlay = [
        "Pasted #{pasted.size} lines, #{text.size} characters:",
        "",
        *pasted.first(5).map { "  #{it}" },
        *("  … #{pasted.size - 5} more lines" if pasted.size > 5),
        "",
        existing ? "This replaces the existing #{path} (#{existing.lines.size} lines)." : "Save as #{path}?",
        "",
        "Enter saves, any other key cancels.",
      ]
      draw
      return @message = "Paste discarded" unless ENTER.include?(stdscr.getch)

      day.save_input!(text, example: @example)
      [1, 2].each { @results.delete([day.number, it, @example]) } # those results used the old input
      @message = "Saved #{pasted.size} lines to #{path}"
    end

    def input_kind = @example ? "example" : "real"

    # Marks the last run part as done, saving its answer as the one AoC accepted,
    # or unmarks it if it already is.
    def toggle_done
      return @message = "Run a part first; d marks the last run part as done" unless @last_run

      number, part, example = @last_run
      if @progress.done?(number, part)
        @progress.unmark!(number, part)
        return @message = "Day #{number} part #{part} no longer marked as done"
      end

      result = @results[@last_run]
      return @message = "Run part #{part} on the real input to mark it as done" if example
      return @message = "The last run has no answer to mark as done" unless result.status == :ok

      @progress.mark!(number, part, result.value)
      @message = "Day #{number} part #{part} marked as done #{CHECK} (accepted answer: #{result.value})"
    end

    # The part is done, but its latest run on the real input gave a different answer.
    def mismatch?(number, part)
      result = @results[[number, part, false]]
      @progress.done?(number, part) && result&.status == :ok &&
        result.value.to_s != @progress.answer(number, part)
    end

    # --- copying the answer ---------------------------------------------------

    # Like pasting, copying goes through the terminal: the OSC 52 escape sequence
    # asks it to put the (base64-encoded) text on the system clipboard.
    def copy_answer
      result = @last_run && @results[@last_run]
      return @message = "Nothing to copy yet, run a part first" unless result
      return @message = "The last run part has no answer to copy" unless result.status == :ok

      answer = result.value.to_s
      STDOUT.write("\e]52;c;#{[answer].pack("m0")}\a")
      STDOUT.flush
      number, part, example = @last_run
      @message = "Copied #{answer} (day #{number} part #{part}, #{example ? "example" : "real"} input)"
    end

    # --- drawing ------------------------------------------------------------

    def draw
      return draw_too_small if too_small?

      stdscr.noutrefresh # flush stdscr first (e.g. after a resize) so it can't paint over the windows later
      draw_header
      draw_list
      draw_detail
      draw_status
      @windows.each(&:noutrefresh)
      doupdate
    end

    def draw_too_small
      stdscr.erase
      put(stdscr, 0, 0, "Terminal too small (min #{MIN_WIDTH}x#{MIN_HEIGHT}). q quits.")
      stdscr.refresh
    end

    def draw_header
      win = @header
      win.erase
      win.bkgd(color(:bar))
      put(win, 0, 1, "Advent of Code #{YEAR}   #{CHECK} #{@progress.count}/#{@days.size * 2}", A_BOLD)
      mode = @example ? "[example input]" : "[real input]"
      mode = "[watching day #{@watch[:day].number} part #{@watch[:part]}]  #{mode}" if @watch
      put(win, 0, win.maxx - mode.size - 1, mode, A_BOLD)
    end

    def draw_list
      win = @list
      win.erase
      visible = win.maxy - 2
      offset = [@index - visible + 1, 0].max
      @days[offset, visible].each_with_index do |d, row|
        y = row + 1
        selected = d.equal?(day)
        attr = if selected then color(:cursor) | (@progress.day_done?(d.number) ? A_BOLD : A_NORMAL)
               elsif @progress.day_done?(d.number) then color(:ok) | A_BOLD
               elsif d.solution? then A_NORMAL
               else A_DIM
               end
        put(win, y, 1, format(" Day %2d", d.number).ljust(win.maxx - 2), attr)
        [1, 2].each_with_index do |part, i|
          glyph, glyph_attr = marker(d.number, part)
          put(win, y, win.maxx - 4 + i, glyph, selected ? attr : glyph_attr)
        end
      end
      frame(win, "Days")
    end

    def marker(number, part)
      return ["≠", color(:error) | A_BOLD] if mismatch?(number, part)
      return [CHECK, color(:ok) | A_BOLD] if @progress.done?(number, part)

      case @results[[number, part, @example]]&.status
      when :ok then ["•", A_NORMAL]
      when :error then ["!", color(:error) | A_BOLD]
      else ["·", A_DIM]
      end
    end

    def draw_detail
      win = @detail
      win.erase
      if @overlay
        @overlay.each_with_index { |line, i| put(win, 2 + i, 2, line) }
        return frame(win, "Day #{day.number}: paste #{input_kind} input")
      end

      solution = day.solution? ? relative(day.solution_path) : "missing, press n to create"
      put(win, 2, 2, "Solution")
      put(win, 2, 12, solution, day.solution? ? A_NORMAL : A_DIM)

      input = day.input(example: @example)
      input_info = relative(day.input_path(example: @example))
      input_info += input ? "  (#{input.lines.size} lines)" : "  (missing)"
      put(win, 3, 2, "Input")
      put(win, 3, 12, input_info, input ? A_NORMAL : A_DIM)

      [1, 2].each do |part|
        draw_part(win, 4 + part, part, @results[[day.number, part, @example]])
      end

      draw_output(win, OUTPUT_TOP)
      frame(win, "Day #{day.number}")
    end

    def draw_part(win, y, part, result)
      put(win, y, 2, "Part #{part}", A_BOLD)
      accepted = @progress.answer(day.number, part)
      mismatch = mismatch?(day.number, part) && !@example
      put(win, y, 9, mismatch ? "≠" : CHECK, color(mismatch ? :error : :ok) | A_BOLD) if accepted

      text, attr = case result&.status
                   when nil then ["not run", A_DIM]
                   when :not_implemented then ["not implemented", A_DIM]
                   when :error then return put(win, y, 12, result.error, color(:error))
                   when :ok then [result.value.inspect, color(mismatch ? :error : :ok) | A_BOLD]
                   end
      put(win, y, 12, text, attr)

      time = result&.status == :ok ? format_seconds(result.seconds) : ""
      put(win, y, win.maxx - time.size - 2, time, A_DIM)

      # On the real input a matching answer needs no note; otherwise show the accepted one.
      return unless accepted && (mismatch || @example || result.nil? || result.status != :ok)

      note = mismatch ? "≠ accepted #{accepted}" : "(accepted #{accepted})"
      put(win, y, 12 + text.size + 3, note, mismatch ? color(:error) | A_BOLD : A_DIM)
    end

    def draw_output(win, top)
      return if top >= win.maxy - 1

      win.setpos(top, 1)
      win.attron(A_DIM) { win.addstr("─" * (win.maxx - 2)) }
      put(win, top, 2, " Output ", color(:title) | A_BOLD)

      lines = output_lines
      height = output_height
      @scroll = @scroll.clamp(0, max_scroll) # the pane may have grown since
      first = [lines.size - height - @scroll, 0].max
      lines[first, height].each_with_index do |line, i|
        put(win, top + 1 + i, 2, line, line.match?(/\A\[part \d\]\z/) ? A_DIM : A_NORMAL)
      end
      return if lines.size <= height

      position = " #{first + 1}–#{first + [height, lines.size].min} of #{lines.size}, PgUp/PgDn Home/End "
      put(win, top, win.maxx - position.size - 2, position, A_DIM)
    end

    def output_lines
      lines = [1, 2].flat_map do |part|
        output = @results[[day.number, part, @example]]&.output.to_s
        output.empty? ? [] : ["[part #{part}]", *output.lines(chomp: true)]
      end
      lines.empty? ? ["(nothing printed)"] : lines
    end

    def output_height = @detail && !too_small? ? [@detail.maxy - OUTPUT_TOP - 2, 0].max : 0
    def max_scroll = [output_lines.size - output_height, 0].max

    def draw_status
      win = @status
      win.erase
      win.bkgd(color(:bar))
      put(win, 0, 1, @message || HELP)
    end

    # --- helpers ------------------------------------------------------------

    # Border and title, drawn last so overlong content can't overwrite the border.
    def frame(win, title)
      win.box
      put(win, 0, 2, " #{title} ", color(:title) | A_BOLD)
    end

    # Writes text at (y, x), cut off at the window's right edge.
    def put(win, y, x, text, attr = A_NORMAL)
      return if y.negative? || y >= win.maxy || x >= win.maxx

      win.setpos(y, x)
      win.attron(attr) { win.addstr(text.to_s.tr("\n", " ")[0, win.maxx - x]) }
    end

    def color(name) = color_pair(COLORS.fetch(name))

    def relative(path) = path.delete_prefix("#{ROOT}/")

    def format_seconds(seconds)
      if seconds < 1 then format("%.2f ms", seconds * 1000)
      else format("%.2f s", seconds)
      end
    end
  end
end
