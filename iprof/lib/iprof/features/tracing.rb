# frozen_string_literal: true

# What is traced. Profile mode only: with trace folders these options are an error.
Iprof.feature :tracing do
  option :tracing_backends, group: 'Tracing', advanced: true, scope: :profile, kind: :value,
                            arg: 'BACKEND[:MODE],...', type: Iprof::Types::BackendModeList.new,
                            help: 'Backends to trace, each with an optional mode (minimal|default|full). all = every backend'
  option :tracing_off, group: 'Tracing', advanced: true, scope: :profile,
                       help: 'Run the program directly: no tracing, no summary. Combine with --sampling-on for sampling only'
  option :tracing_ranks, group: 'Tracing', advanced: true, scope: :profile, kind: :value, arg: 'LIST',
                         type: Iprof::Types::RankList.new, help: 'MPI ranks to trace, comma-separated; -1 = all (default)'
  option :tracing_profile, group: 'Tracing', advanced: true, scope: :profile, kind: :value, arg: 'yes|no',
                           type: Iprof::Types::YesNo.new, help: 'Device profiling. Default yes'

  option :sampling_on, group: 'Sampling', advanced: true, scope: :profile,
                       help: 'Sample counters while the program runs; the data goes in the timeline'
  option :sampling_backends, group: 'Sampling', advanced: true, scope: :profile, kind: :value,
                             arg: 'BACKEND[:MS],...', type: Iprof::Types::SamplerList.new,
                             help: 'Samplers to use (heartbeat, ze, cxi), each with an optional period in ms. ' \
                                   "all = every sampler (default). Default period #{Iprof::SAMPLING_PERIOD_MS}"

  tracing_keys = %i[tracing_backends tracing_ranks tracing_profile].freeze

  rule do |c|
    if c.given?(:tracing_off)
      tracing_keys.select { |k| c.given?(k) }.each do |k|
        c.warn("ignored: --#{Iprof::Spec.by_key[k].long} (tracing is off)")
      end
    end

    c.fail!('--sampling-backends needs --sampling-on') if c.given?(:sampling_backends) && !c.given?(:sampling_on)

    ranks = c.opt(:tracing_ranks)
    c.fail!("--tracing-ranks: -1 (all) cannot be combined with other ranks") if ranks && ranks.key?(-1) && ranks.size > 1
  end

  plan do |c|
    next unless c.mode == :profile

    backends = Iprof::Types::BackendModeList.expand(c.opt(:tracing_backends) || { 'all' => 'default' })
    ranks = c.opt(:tracing_ranks) ? c.opt(:tracing_ranks).keys : [-1]
    c.main.merge!(tracing: !c.given?(:tracing_off), backends: backends, ranks: ranks,
                  device_profiling: c.given?(:tracing_profile) ? c.opt(:tracing_profile) : true)
    next unless c.given?(:sampling_on)

    c.main[:sampling] = Iprof::Types::SamplerList.expand(c.opt(:sampling_backends))
  end
end
