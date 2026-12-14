# frozen_string_literal: true

require_relative 'test_helper'

class CLITest < Minitest::Test
  include Helpers

  def traces_env(**kw)
    FakeEnv.new(traces: %w[runs/a runs/b], **kw)
  end

  # --- help, version, errors
  def test_bare_help
    r = cli
    assert_equal 0, r.code
    assert_includes r.out, 'Usage: iprof [OPTIONS] [--] COMMAND [ARGS...]'
  end

  def test_help_version_completion
    assert_includes cli('--help').out, '--summary-off'
    assert_includes cli('--version').out, 'prototype-e'
    assert_includes cli('--completion', 'bash').out, '_iprof()'
    assert_includes cli('--completion', 'zsh').out, 'compdef _iprof iprof'
  end

  def test_complete_protocol
    r = cli('--complete', '--', '--tracing-backends', 'ze,mp')
    assert_equal ["nospace", 'ze,mpi'], r.out.lines.map(&:chomp)
  end

  def test_unknown_option_suggests
    r = cli('--sumary-json', 'app')
    assert_equal 2, r.code
    assert_includes r.err, 'Did you mean --summary-json?'
  end

  def test_no_abbreviations
    assert_equal 2, cli('--sum', 'app').code
  end

  def test_unexpected_error_exits_125
    ex = Class.new(Iprof::Executor) do
      def do_profile(**)
        raise('boom')
      end
    end.new
    out = StringIO.new
    err = StringIO.new
    assert_equal 125, Iprof::CLI.run(%w[app], env: FakeEnv.new, executor: ex, out: out, err: err)
    assert_includes err.string, Iprof::ISSUES
  end

  # --- modes and targets
  def test_profile_plan
    p = plan('--timeline', 'app', '--size', '3')
    assert_equal %i[profile summary timeline], p.ops
    assert_equal %w[app --size 3], p.main[:program]
    assert_equal '2026-01-02_03-04-05.timeline.pftrace', p.find(:timeline)[:dest]
    assert_equal '-', p.find(:summary)[:dest]
  end

  def test_analyze_several_traces_gives_one_output
    p = plan('runs/a', 'runs/b', '--timeline', env: traces_env)
    assert_equal :analyze, p.mode
    assert_equal %w[runs/a runs/b], p.main[:traces]
    assert_equal 1, p.ops.count(:summary)
  end

  def test_dashdash_forces_profile
    assert_equal :profile, plan('--', 'runs/a', env: traces_env(commands: %w[runs/a])).mode
  end

  def test_trace_and_command_ambiguity
    r = cli('runs', env: FakeEnv.new(traces: %w[runs], commands: %w[runs]))
    assert_equal 2, r.code
    assert_includes r.err, 'both a saved trace and a command'
  end

  def test_mixed_targets
    r = cli('runs/a', 'app', env: traces_env)
    assert_equal 2, r.code
    assert_includes r.err, 'mixing saved traces and a program'
  end

  def test_unknown_program_and_bare_optional_hint
    r = cli('--timeline', 't.pftrace', env: FakeEnv.new)
    assert_equal 2, r.code
    assert_includes r.err, 'Did you mean --timeline=t.pftrace'
  end

  def test_stdin_traces
    p = plan('-', env: traces_env(stdin: %w[runs/a]))
    assert_equal %w[runs/a], p.main[:traces]
  end

  def test_last_trace
    assert_equal %w[runs/b], plan('--trace-last', env: traces_env).main[:traces]
    r = cli('--trace-last')
    assert_equal 2, r.code
    assert_includes r.err, 'Profile with --trace-save-raw'
    assert_equal 2, cli('--trace-last', 'runs/a', env: traces_env).code
  end

  def test_list_traces
    r = cli('--trace-list', env: traces_env)
    assert_equal "runs/a\nruns/b\n", r.out
    assert_equal 2, cli('--trace-list', 'app', env: traces_env).code
  end

  # --- scopes
  def test_tracing_options_are_errors_with_traces
    r = cli('--tracing-ranks', '0', 'runs/a', env: traces_env)
    assert_equal 2, r.code
    assert_includes r.err, 'only applies when profiling a program'
  end

  def test_save_raw_trace_needs_a_program
    assert_equal 2, cli('--trace-save-raw', 'runs/a', env: traces_env).code
  end

  # --- reports
  def test_summary_options
    s = plan('--summary=out.txt', '--summary-json', '--summary-name-width', '0', '--summary-backends-levels', 'all:2,ze:1',
             '--summary-extended', 'app', env: FakeEnv.new(dirs: %w[. runs])).find(:summary)
    assert_equal 'out.txt', s[:dest]
    assert s[:json] && s[:extended]
    assert_equal 0, s[:name_width]
    assert_equal({ 'all' => 2, 'ze' => 1 }, s[:backends_levels])
  end

  def test_summary_default_names
    assert_equal '2026-01-02_03-04-05.summary.txt', plan('--summary', 'app').find(:summary)[:dest]
    assert_equal '2026-01-02_03-04-05.summary.json', plan('--summary', '--summary-json', 'app').find(:summary)[:dest]
  end

  def test_names_never_overwrite
    env = FakeEnv.new(existing: %w[2026-01-02_03-04-05.timeline.pftrace])
    assert_equal '2026-01-02_03-04-05.timeline-1.pftrace', plan('--timeline', 'app', env: env).find(:timeline)[:dest]
  end

  def test_summary_off_warns_about_ignored_options
    p = plan('--summary-off', '--summary-extended', 'app')
    refute_includes p.ops, :summary
    assert_equal ['ignored: --summary-extended (no summary requested)'], p.warnings
    assert_includes cli('--summary-off', '--summary-json', 'app').err, 'warning: ignored: --summary-json'
  end

  def test_validation
    assert_equal 2, cli('--summary-name-width', 'x', 'app').code
    assert_equal 2, cli('--summary-backends-levels', 'bogus:2', 'app').code
    assert_equal 2, cli('--summary=', 'app').code
    assert_equal 2, cli('--summary=nodir/x.txt', 'app').code
    assert_equal 2, cli('--summary=a', '--timeline=a', 'app', env: FakeEnv.new).code
  end

  # --- saved traces
  def test_save_traces
    p = plan('--trace-save-raw', '--trace-save-aggreg=runs/agg', 'app')
    assert_equal({ stage: :raw, path: '/th/thapi-traces/thapi-2026-01-02_03-04-05', from: :run }, p.find(:save_trace))
    assert_equal 2, p.ops.count(:save_trace)
    assert_empty p.notes
  end

  def test_conversion
    p = plan('runs/a', '--trace-save-aggreg=runs/agg', env: traces_env)
    assert_equal :trace, p.find(:save_trace)[:from]
  end

  def test_no_trace_note_and_quiet
    assert_includes cli('app').err, 'No trace saved'
    refute_includes cli('-q', 'app').err, 'No trace saved'
  end

  def test_existing_trace_dir_is_an_error
    assert_equal 2, cli('--trace-save-raw=runs', 'app', env: FakeEnv.new(existing: %w[runs])).code
  end

  # --- tracing
  def test_tracing_backends_default_and_modes
    assert_equal %w[default], plan('app').main[:backends].values.uniq
    b = plan('--tracing-backends', 'ze,mpi:minimal', 'app').main[:backends]
    assert_equal({ 'ze' => 'default', 'mpi' => 'minimal' }, b)
    b = plan('--tracing-backends=all:full,mpi:minimal', 'app').main[:backends]
    assert_equal 'minimal', b['mpi']
    assert_equal 'full', b['cuda']
  end

  def test_other_tracing_options
    m = plan('--tracing-ranks', '0,1', '--tracing-profile=no', 'app').main
    assert_equal [0, 1], m[:ranks]
    assert_nil m[:sampling]
    assert m[:tracing]
    assert_equal false, m[:device_profiling]
    assert_equal [-1], plan('--tracing-ranks', '-1', 'app').main[:ranks]
    assert_equal 2, cli('--tracing-ranks', '-1,2', 'app').code
    assert_equal 2, cli('--tracing-backends', 'ze:fast', 'app').code
    assert_equal 2, cli('--tracing-profile', 'maybe', 'app').code
  end

  # --- tracing off and sampling
  def test_sampling_defaults_and_periods
    assert_equal({ 'heartbeat' => 100, 'ze' => 100, 'cxi' => 100 }, plan('--sampling-on', 'app').main[:sampling])
    assert_equal({ 'ze' => 100, 'cxi' => 100 }, plan('--sampling-on', '--sampling-backends', 'ze,cxi', 'app').main[:sampling])
    assert_equal({ 'ze' => 50, 'cxi' => 100 }, plan('--sampling-on', '--sampling-backends', 'ze:50,cxi', 'app').main[:sampling])
    assert_equal({ 'heartbeat' => 50, 'ze' => 50, 'cxi' => 50 }, plan('--sampling-on', '--sampling-backends', 'all:50', 'app').main[:sampling])
    assert_equal({ 'heartbeat' => 100, 'ze' => 100, 'cxi' => 10 }, plan('--sampling-on', '--sampling-backends', 'all,cxi:10', 'app').main[:sampling])
    assert_equal({ 'heartbeat' => 50, 'ze' => 50, 'cxi' => 10 }, plan('--sampling-on', '--sampling-backends', 'cxi:10,all:50', 'app').main[:sampling])
  end

  def test_sampling_errors
    assert_equal 2, cli('--sampling-backends', 'ze', 'app').code
    assert_equal 2, cli('--sampling-on', '--sampling-backends', 'ze:0', 'app').code
    assert_equal 2, cli('--sampling-on', '--sampling-backends', 'ze:fast', 'app').code
    assert_equal 2, cli('--sampling-on', '--sampling-backends', '50', 'app').code
    assert_equal 2, cli('--sampling-on', '--sampling-backends', 'nic', 'app').code
    assert_equal 2, cli('--sampling-on', '--sampling-period', '50', 'app').code
  end

  def test_tracing_off
    p = plan('--tracing-off', 'app')
    refute p.main[:tracing]
    assert_equal %i[profile], p.ops
    p = plan('--tracing-off', '--tracing-ranks', '0', '--sampling-on', '--timeline', 'app')
    assert_equal %i[profile timeline], p.ops
    assert_equal ['ignored: --tracing-ranks (tracing is off)'], p.warnings
    assert_includes plan('--tracing-off', '--timeline', 'app').warnings.join, '--timeline'
    assert_equal 0, cli('--tracing-off', 'app').code
  end

  def test_dry_run_prints_the_plan
    r = cli('-n', 'app')
    assert_equal 0, r.code
    assert_includes r.out, 'profile'
    refute_includes r.out, 'would'
  end

  def test_executor_gets_the_actions
    seen = []
    ex = Class.new(Iprof::Executor) do
      define_method(:do_profile) { |**a| seen << [:profile, a[:program]]; 7 }
      define_method(:do_summary) { |**a| seen << [:summary, a[:dest]] }
    end.new
    code = Iprof::CLI.run(%w[app -x], env: FakeEnv.new, executor: ex, out: StringIO.new, err: StringIO.new)
    assert_equal 7, code
    assert_equal [[:profile, %w[app -x]], [:summary, '-']], seen
  end
end
