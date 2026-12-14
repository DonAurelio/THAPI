# frozen_string_literal: true

require 'logger'
require 'set'

module Iprof
  # What the engine (xprof.rb) needs to run, with the defaults of the old command line.
  # ThapiExecutor builds it from the Plan; the engine only reads it (it is frozen).
  class Config
    # Fresh values on each call: some defaults are mutable.
    def self.defaults
      {
        # what is traced
        backends: [],               # "name:level" of each traced backend (the level is for the reports)
        backend_names: [],          # the backends to trace
        tracing_mode: 'default',    # minimal | default | full, one for all the backends
        traced_ranks: Set[-1],      # MPI ranks to trace, -1 = all
        profile: true,              # device profiling
        sample: false,              # counters sampling
        debug: Logger::ERROR,       # Logger level
        # reports
        analysis: true,             # run the reports at all
        json: false,
        extended: false,
        kernel_verbose: false,
        max_name_size: 80,          # -1 = no limit
        analysis_output: nil,       # file of the summary, nil = stdout
        timeline: nil,              # file of the timeline, nil = none
        summary_too: false,         # the summary was asked together with the timeline
        # traces
        replay: nil,                # saved trace to analyze instead of running a program
        trace_output: nil,          # folder of the trace to keep
        aggreg_output: nil,         # folder of the aggregated trace to keep (summary and timeline)
        trace_discard: false,       # remove the trace once the reports are done
        # parked features (see TODO.MD): the engine still has code for them, the CLI cannot ask for them
        archive: false,
        trace: false,
        metadata: false
      }
    end

    FIELDS = defaults.keys.freeze

    attr_reader(*FIELDS)

    def initialize(**given)
      unknown = given.keys - FIELDS
      raise ArgumentError, "unknown Config field(s): #{unknown.join(', ')}" unless unknown.empty?

      self.class.defaults.merge(given).each { |name, value| instance_variable_set("@#{name}", value) }
      freeze
    end

    def to_h
      FIELDS.to_h { |name| [name, public_send(name)] }
    end
  end
end
