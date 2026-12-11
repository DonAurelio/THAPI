# frozen_string_literal: true

# Saved traces: save them, list them, analyze the latest one. Nothing is saved unless asked.
Iprof.feature :traces do
  dirs = Iprof::Types::NewDir.new
  suffixes = { raw: '', interval: '-interval', aggreg: '-aggreg' }.freeze

  option :trace_save_raw, group: 'Traces', advanced: true, scope: :profile, kind: :optional, arg: 'PATH', type: dirs,
                         help: 'Save the raw trace (large). Bare = $THAPI_HOME/thapi-traces/thapi-DATETIME'
  option :trace_save_interval, group: 'Traces', advanced: true, kind: :optional, arg: 'PATH', type: dirs,
                              help: 'Save the interval trace. Profile mode, or conversion of a saved raw trace'
  option :trace_save_aggreg, group: 'Traces', advanced: true, kind: :optional, arg: 'PATH', type: dirs,
                            help: 'Save the aggregated trace (smallest). Profile mode, or conversion of a larger trace'
  option :trace_list, group: 'Traces', advanced: true, scope: :list, help: 'List saved traces'
  option :trace_last, group: 'Traces', advanced: true, scope: :analyze, help: 'Analyze the latest saved trace'

  rule do |c|
    next unless c.given?(:trace_list)

    c.fail!('--trace-list cannot be combined with traces, a program or --trace-last') if c.req.targets.any? || c.given?(:trace_last)
  end

  plan do |c|
    next if c.mode == :list

    saved = suffixes.select { |stage, _| c.given?(:"trace_save_#{stage}") }
    saved.each do |stage, suffix|
      given = c.opt(:"trace_save_#{stage}")
      path = given == :default ? File.join(c.env.trace_root, "thapi-#{c.stamp}#{suffix}") : given
      if given != :default
        c.fail!("'#{path}' already exists. Choose another --trace-save-#{stage} path") if c.env.exist?(path)
        c.fail!("directory '#{File.dirname(path)}' does not exist") unless c.env.dir?(File.dirname(path))
      end
      c.add(:save_trace, stage: stage, path: path, from: c.mode == :profile ? :run : :trace)
    end
    if saved.empty? && c.mode == :profile
      c.note('No trace saved. To analyze this run again, rerun with --trace-save-raw.')
    end
  end
end
