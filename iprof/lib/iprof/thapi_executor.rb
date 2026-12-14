# frozen_string_literal: true

require 'logger'
require 'set'

module Iprof
  # A valid command line that the engine cannot do yet (see TODO.MD). Exit code 2.
  class NotImplementedYet < UsageError; end

  # The seam with THAPI (phase 1). It turns the whole Plan into the option hash that the old
  # parser of xprof.rb used to build, then runs the old engine once (xprof_run).
  # Phase 2 replaces the hash with a Config object.
  class ThapiExecutor < Executor
    # Default summary level per backend (the defaults of the old --backends option).
    LEVELS = { 'mpi' => 3, 'omp' => 2, 'cl' => 1, 'ze' => 1, 'cuda' => 1,
               'hip' => 1, 'cxi' => 4, 'itt' => 5, 'pytorch' => 6 }.freeze

    # engine: ->(options, argv) { exit_code }; replaced in tests.
    def initialize(out: $stdout, err: $stderr, engine: nil)
      super(out: out, err: err)
      @engine = engine || method(:run_xprof)
    end

    def run(plan)
      return super if plan.mode == :list # do_list_traces says it is not available yet

      options, argv = translate(plan)
      @engine.call(options, argv)
    end

    def do_list_traces(**)
      not_yet('--trace-list')
    end

    # Plan -> [options, argv]
    #
    # What the old engine can do, by what is asked. A trace is kept only with --trace-save-*;
    # without it the engine removes its trace once the reports are done.
    #   summary                  aggregated trace (--trace-save-aggreg)
    #   summary + timeline       interval trace, then an aggregated trace for the summary;
    #                            the interval one always goes (--trace-save-aggreg keeps the other)
    #   timeline                 interval trace (--trace-save-interval)
    #   neither                  raw trace, only to save it (--trace-save-raw)
    def translate(plan)
      main = plan.main
      summary = plan.find(:summary)
      timeline = plan.find(:timeline)
      saves = plan.actions.select { |op, _| op == :save_trace }.map(&:last)
      analyze = plan.mode == :analyze

      not_yet('--tracing-off') if main[:tracing] == false
      not_yet('several trace folders') if analyze && main[:traces].size > 1
      not_yet('--summary-off without --timeline or --trace-save-*') if !summary && !timeline && saves.empty?
      not_yet('several --trace-save-* flags') if saves.size > 1
      not_yet('--summary-mangled-names') if summary && summary[:mangled_names]

      save = saves.first
      not_yet('converting a saved trace with --trace-save-*') if save && analyze
      allowed = if timeline && summary then :aggreg elsif summary then :aggreg elsif timeline then :interval else :raw end
      not_yet("--trace-save-#{save[:stage]} together with #{report_name(summary, timeline)}") if save && save[:stage] != allowed

      options = base_options(main, summary)
      options[:timeline] = timeline[:dest] if timeline
      options[:analysis] = !(summary.nil? && timeline.nil?)
      options[:debug] = Logger::INFO if main[:debug]
      sampling(main, options)

      if analyze
        # A saved trace goes through the same reports. With both, the summary needs the aggregated trace.
        not_yet('--summary together with --timeline on a saved trace') if summary && timeline
        options[:replay] = main[:traces].first
        return [options, []]
      end

      options[:'summary-too'] = true if summary && timeline
      options[:'trace-discard'] = true unless save
      if save
        # With a timeline and a summary the aggregated trace is built after the interval one.
        options[summary && timeline ? :'aggreg-output' : :'trace-output'] = save[:path]
      end
      [options, main[:program]]
    end

    private

    def base_options(main, summary)
      names = main[:backends]&.keys || LEVELS.keys
      modes = main[:backends]&.values&.uniq || ['default']
      not_yet('different tracing modes per backend') if modes.size > 1

      options = {
        backends: levels(names, summary ? summary[:backends_levels] : {}),
        'backend-names': names,
        'tracing-mode': modes.first,
        'traced-ranks': Set.new(main[:ranks] || [-1]),
        profile: main.fetch(:device_profiling, true),
        archive: false,
        debug: Logger::ERROR,
        'max-name-size': 80
      }
      return options unless summary

      options[:json] = true if summary[:json]
      options[:extended] = true if summary[:extended]
      options[:'kernel-verbose'] = true if summary[:kernel_details]
      options[:'max-name-size'] = summary[:name_width].zero? ? -1 : summary[:name_width]
      options[:'analysis-output'] = summary[:dest] unless summary[:dest] == '-'
      options
    end

    # "all:N" sets every backend, a specific backend overrides it, the rest keep their default.
    def levels(names, given)
      names.map { |n| "#{n}:#{given[n] || given['all'] || LEVELS.fetch(n)}" }
    end

    # Today's engine has one switch for sampling: every sampler at its own period.
    def sampling(main, options)
      return unless main[:sampling]

      all = main[:sampling].keys.sort == SAMPLERS.sort && main[:sampling].values.uniq == [SAMPLING_PERIOD_MS]
      not_yet('--sampling-backends with a selection or a period') unless all
      options[:sample] = true
    end

    def report_name(summary, timeline)
      return 'a summary and a timeline' if summary && timeline

      timeline ? '--timeline' : (summary ? 'a summary' : '--summary-off')
    end

    def not_yet(what)
      raise NotImplementedYet, "#{what} is not implemented yet (see TODO.MD)"
    end

    def run_xprof(options, argv)
      require 'xprof'
      xprof_run(options, argv)
    end
  end
end
