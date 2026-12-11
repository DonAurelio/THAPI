# frozen_string_literal: true

module Iprof
  # Glue: argv -> Request -> Plan -> Executor, plus exit codes.
  #   0 ok   2 usage error   125 unexpected error   130 interrupted   (the program's own code is returned as is)
  module CLI
    module_function

    def run(argv, env: Env.new, executor: nil, out: $stdout, err: $stderr)
      return complete(argv.drop(1), env, out) if argv.first == '--complete'

      req = Parser.parse(argv, env)
      o = req.opts
      color = out.tty? && !o[:no_color] && ENV['NO_COLOR'].to_s.empty?
      return say(out, Help.full(color)) if o[:help]
      return say(out, "iprof #{VERSION}") if o[:version]
      return say(out, Completion.script(o[:completion])) if o[:completion]

      plan = Resolver.call(req, env)
      return say(out, Help.bare) if plan.mode == :help

      plan.warnings.each { |w| err.puts "iprof: warning: #{w}" }
      plan.notes.each { |n| err.puts n } unless o[:quiet]
      return dry_run(plan, out) if o[:dry_run]

      (executor || Executor.new(out: out, err: err)).run(plan)
    rescue UsageError => e
      err.puts "iprof: #{e.message}", "Run 'iprof --help' for all options."
      2
    rescue Interrupt
      err.puts 'iprof: interrupted'
      130
    rescue StandardError => e
      err.puts "iprof: unexpected error: #{e.message}"
      err.puts e.backtrace if argv.include?('-d') || argv.include?('--debug')
      err.puts "Please report it (run with -d for the traceback): #{ISSUES}"
      125
    end

    def say(out, text)
      out.puts(text)
      0
    end

    def dry_run(plan, out)
      plan.lines.each { |l| out.puts l }
      0
    end

    # iprof --complete -- WORDS...  (used by the completion scripts; the last word is the one being typed)
    def complete(argv, env, out)
      words = argv.first == '--' ? argv.drop(1) : argv
      directive, candidates = Completion::Engine.query(words, env)
      out.puts directive
      candidates.each { |c| out.puts c }
      0
    end
  end
end
