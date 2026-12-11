# frozen_string_literal: true

# Reports: what iprof produces from a run or from saved traces (profile and analyze mode alike).
Iprof.feature :reports do
  files = Iprof::Types::OutFile.new
  option :timeline, group: 'Reports', kind: :optional, arg: 'FILE', type: files,
                    help: 'Also write a timeline. Bare = DATETIME.timeline.pftrace'
  option :summary, group: 'Reports', kind: :optional, arg: 'FILE', type: files,
                   help: 'Save the summary to a file instead of stdout. Bare = DATETIME.summary.txt'
  option :summary_json, group: 'Reports', help: 'Summary as formatted JSON instead of text'
  option :summary_off, group: 'Reports', help: 'Do not produce a summary'
  option :summary_extended, group: 'Reports', help: 'One table per host, process, thread and device'
  option :summary_kernel_details, group: 'Reports', help: 'Split kernels by SIMD width and size'
  option :summary_mangled_names, group: 'Reports', help: 'Show mangled kernel names'
  option :summary_name_width, group: 'Reports', kind: :value, arg: 'N', type: Iprof::Types::Int.new(min: 0),
                              help: 'Truncate kernel names to N characters, 0 = full name. Default 80'
  option :summary_backends_levels, group: 'Reports', kind: :value, arg: 'BACKEND:N,...',
                                   type: Iprof::Types::BackendLevels.new,
                                   help: 'How deep to group API calls per backend (all:N = every backend)'

  detail_keys = %i[summary_json summary_extended summary_kernel_details summary_mangled_names
                   summary_name_width summary_backends_levels summary].freeze

  rule do |c|
    next unless c.given?(:summary_off)

    detail_keys.select { |k| c.given?(k) }.each do |k|
      c.warn("ignored: --#{Iprof::Spec.by_key[k].long} (no summary requested)")
    end
  end

  plan do |c|
    next if c.mode == :list

    # --tracing-off: the summary has nothing to show (sampling goes in the timeline only)
    # and the timeline only has data with --sampling-on.
    untraced = c.mode == :profile && c.given?(:tracing_off)
    if untraced
      c.warn('ignored: --summary (tracing is off)') if c.given?(:summary)
      c.warn('ignored: --timeline (tracing is off and no --sampling-on)') if c.given?(:timeline) && !c.given?(:sampling_on)
    end

    unless c.given?(:summary_off) || untraced
      ext = c.given?(:summary_json) ? 'json' : 'txt'
      c.add(:summary, dest: c.dest(:summary, "summary.#{ext}", '-'), json: c.given?(:summary_json),
                      extended: c.given?(:summary_extended), kernel_details: c.given?(:summary_kernel_details),
                      mangled_names: c.given?(:summary_mangled_names),
                      name_width: c.opt(:summary_name_width) || 80,
                      backends_levels: c.opt(:summary_backends_levels) || {})
    end
    timeline = untraced && !c.given?(:sampling_on) ? nil : c.dest(:timeline, 'timeline.pftrace', nil)
    c.fail!('--timeline=- would write binary data to the terminal') if timeline == '-' && c.env.tty?
    c.add(:timeline, dest: timeline) if timeline
  end

  # Checked after all plans: destinations must differ and their folders must exist.
  rule do |c|
    next unless c.given?(:summary) && c.given?(:timeline)

    s = c.opt(:summary)
    t = c.opt(:timeline)
    c.fail!("--summary and --timeline both write to '#{s}'") if s == t && s != :default && s != '-'
  end
end
