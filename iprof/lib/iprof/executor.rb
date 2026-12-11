# frozen_string_literal: true

module Iprof
  # The only seam with THAPI. Subclass and override the do_<op> methods; each receives the action's
  # arguments as keywords (see Plan). do_profile returns the program's exit code. This stub prints
  # what it would do and traces nothing.
  class Executor
    def initialize(out: $stdout, err: $stderr)
      @out = out
      @err = err
    end

    def run(plan)
      code = 0
      plan.actions.each do |op, args|
        result = send(:"do_#{op}", **args)
        code = result if op == :profile && result.is_a?(Integer)
      end
      code
    end

    def do_profile(**args)
      show(:profile, args)
    end

    def do_analyze(**args)
      show(:analyze, args)
    end

    def do_save_trace(**args)
      show(:save_trace, args)
    end

    def do_list_traces(traces:)
      traces.each { |p| @out.puts p }
      0
    end

    def do_summary(**args)
      show(:summary, args)
      @err.puts "Summary saved to #{args[:dest]}" unless args[:dest] == '-'
    end

    def do_timeline(**args)
      show(:timeline, args)
    end

    private

    def show(op, args)
      @out.puts format('iprof (prototype: nothing is traced) would %-10s %s', op, args.inspect)
      0
    end
  end
end
