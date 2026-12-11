# frozen_string_literal: true

module Iprof
  # Decides what iprof was given: a program (profile mode) or saved traces (analyze mode).
  #   iprof [OPTIONS] [--] TARGET...
  module Targets
    Result = Struct.new(:mode, :items, keyword_init: true) # mode: :help | :list | :profile | :analyze

    module_function

    def resolve(req, env)
      last = req.given?(:trace_last)
      return Result.new(mode: :list, items: []) if req.given?(:trace_list)
      return Result.new(mode: :help, items: []) if req.targets.empty? && !req.forced && !last

      if last
        raise UsageError, '--trace-last cannot be combined with traces or a program' if req.targets.any?

        latest = env.latest || raise(UsageError, "no saved traces in #{env.trace_root}. Profile with --trace-save-raw to keep one.")
        return Result.new(mode: :analyze, items: [latest])
      end

      mode = pick_mode(req, env)
      items = req.targets == ['-'] && mode == :analyze ? env.stdin_paths : req.targets
      check(mode, items, req, env)
      Result.new(mode: mode, items: items)
    end

    def pick_mode(req, env)
      first = req.targets.first
      return :profile if req.forced || !(first == '-' || env.trace?(first))

      if !first.include?('/') && env.which(first)
        raise UsageError, "'#{first}' is both a saved trace and a command. " \
                          "To analyze the trace: iprof ./#{first}. To run the command: iprof -- #{first}"
      end
      :analyze
    end

    def check(mode, items, req, env)
      raise UsageError, 'give a program after --: iprof -- ./app' if items.empty?

      mode == :analyze ? check_traces(items, env) : check_program(items.first, req, env)
    end

    def check_traces(items, env)
      items.each do |x|
        next if env.trace?(x)
        raise UsageError, "mixing saved traces and a program ('#{x}'): give traces or a program, not both" if env.which(x)

        raise UsageError, "'#{x}' is not a saved trace (no #{Env::MARKER})"
      end
    end

    def check_program(cmd, req, env)
      return if env.which(cmd)

      msg = env.dir?(cmd) ? "cannot run '#{cmd}': it is a directory, and not a saved trace (no #{Env::MARKER})" : "cannot run '#{cmd}': no such file"
      msg += "\nDid you mean --#{req.bare.long}=#{cmd} ? (a name must be attached with '=')" if req.bare
      raise UsageError, msg
    end
  end
end
