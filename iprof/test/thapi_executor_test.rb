# frozen_string_literal: true

require_relative 'test_helper'

# Plan -> option hash of the old engine, with a fake engine: nothing is traced.
class ThapiExecutorTest < Minitest::Test
  include Helpers

  def traces_env
    FakeEnv.new(traces: %w[runs/a runs/b])
  end

  # Runs the CLI with the real executor and a fake engine.
  # Returns [config, command, result]; config and command are nil if the engine was not called.
  def go(*argv, env: FakeEnv.new)
    got = nil
    executor = Iprof::ThapiExecutor.new(engine: ->(config, command) { got = [config, command]; 0 })
    result = cli(*argv, env: env, executor: executor)
    [got&.first, got&.last, result]
  end

  def refused(argv, fragment, env: FakeEnv.new)
    config, _command, r = go(*argv, env: env)
    assert_nil config, "engine ran for: #{argv.join(' ')}"
    assert_equal 2, r.code, argv.join(' ')
    assert_includes r.err, 'not implemented yet (see TODO.MD)'
    assert_includes r.err, fragment
  end

  # --- what a plain run gives

  def test_default_run_is_a_summary_and_nothing_is_kept
    config, command, r = go('app', 'a1')
    assert_equal 0, r.code
    assert_equal %w[app a1], command
    assert config.analysis
    assert config.trace_discard
    assert_nil config.timeline
    refute config.summary_too
    assert_nil config.analysis_output
    assert_nil config.trace_output
    assert_equal 'default', config.tracing_mode
    assert_equal Set[-1], config.traced_ranks
    assert_equal true, config.profile
    assert_equal 80, config.max_name_size
    assert_equal Logger::ERROR, config.debug
  end

  def test_every_backend_with_its_default_level
    config, = go('app')
    assert_equal %w[mpi:3 omp:2 cl:1 ze:1 cuda:1 hip:1 cxi:4 itt:5 pytorch:6], config.backends
    assert_equal %w[mpi omp cl ze cuda hip cxi itt pytorch], config.backend_names
  end

  def test_dry_run_does_not_call_the_engine
    config, _command, r = go('-n', 'app')
    assert_nil config
    assert_equal 0, r.code
  end

  # --- summary config

  def test_summary_options
    config, = go('--summary-json', '--summary-extended', '--summary-kernel-details',
                  '--summary-name-width', '0', '--summary=out.json', 'app')
    assert config.json
    assert config.extended
    assert config.kernel_verbose
    assert_equal(-1, config.max_name_size)
    assert_equal 'out.json', config.analysis_output
  end

  def test_summary_name_width
    config, = go('--summary-name-width', '40', 'app')
    assert_equal 40, config.max_name_size
  end

  def test_levels_all_then_specific_then_default
    config, = go('--summary-backends-levels', 'all:2,ze:1', '--tracing-backends', 'ze,pytorch,cl', 'app')
    # the backends come in the order of the CLI list, not the order typed
    assert_equal %w[cl:2 ze:1 pytorch:2], config.backends
    assert_equal %w[cl ze pytorch], config.backend_names
    config, = go('--summary-backends-levels', 'mpi:9', '--tracing-backends', 'mpi,ze', 'app')
    assert_equal %w[mpi:9 ze:1], config.backends
  end

  # --- tracing config

  def test_ranks_profile_and_debug
    config, = go('--tracing-ranks', '0,1', '--tracing-profile=no', '-d', 'app')
    assert_equal Set[0, 1], config.traced_ranks
    assert_equal false, config.profile
    assert_equal Logger::INFO, config.debug
  end

  def test_one_mode_for_all_backends
    config, = go('--tracing-backends', 'ze:full,mpi:full', 'app')
    assert_equal 'full', config.tracing_mode
  end

  def test_bare_sampling_is_the_old_switch
    config, = go('--sampling-on', 'app')
    assert_equal true, config.sample
    config, = go('app')
    refute config.sample
  end

  # --- timeline

  def test_timeline_alone_gives_summary_and_timeline
    config, = go('--timeline=t.pftrace', 'app')
    assert_equal 't.pftrace', config.timeline
    assert config.summary_too
    assert config.trace_discard
    assert config.analysis
  end

  def test_timeline_without_summary
    config, = go('--summary-off', '--timeline=t.pftrace', 'app')
    assert_equal 't.pftrace', config.timeline
    refute config.summary_too
    assert config.trace_discard
    assert config.analysis
  end

  # --- saving a trace (the only way to keep one)

  def test_save_aggreg_with_a_summary
    config, = go('--trace-save-aggreg=runs/agg', 'app')
    assert_equal 'runs/agg', config.trace_output
    refute config.trace_discard
  end

  def test_save_aggreg_with_summary_and_timeline_goes_to_aggreg_output
    config, = go('--timeline=t.pftrace', '--trace-save-aggreg=runs/agg', 'app')
    assert_equal 'runs/agg', config.aggreg_output
    assert_nil config.trace_output
    assert config.summary_too
    refute config.trace_discard
  end

  def test_save_interval_with_a_timeline_only
    config, = go('--summary-off', '--timeline=t.pftrace', '--trace-save-interval=runs/i', 'app')
    assert_equal 'runs/i', config.trace_output
    refute config.trace_discard
  end

  def test_save_raw_without_reports
    config, = go('--summary-off', '--trace-save-raw=runs/raw', 'app')
    assert_equal 'runs/raw', config.trace_output
    assert_equal false, config.analysis
    refute config.trace_discard
  end

  # --- saved traces

  def test_analyze_a_saved_trace
    config, command, r = go('runs/a', '--summary-json', env: traces_env)
    assert_equal 0, r.code
    assert_equal 'runs/a', config.replay
    assert_equal [], command
    assert config.json
    refute config.trace_discard, 'a saved trace must never be removed'
  end

  def test_timeline_of_a_saved_trace
    config, = go('runs/a', '--summary-off', '--timeline=t.pftrace', env: traces_env)
    assert_equal 'runs/a', config.replay
    assert_equal 't.pftrace', config.timeline
    refute config.trace_discard
  end

  def test_trace_last
    config, = go('--trace-last', env: traces_env)
    assert_equal 'runs/b', config.replay
  end

  # --- not implemented yet: exit 2, a clear message, the engine does not run

  def test_tracing_off
    refused(%w[--tracing-off app], '--tracing-off')
  end

  def test_trace_list
    out = StringIO.new
    executor = Iprof::ThapiExecutor.new(out: out, engine: ->(*) { flunk 'listing must not run the engine' })
    assert_equal 0, cli('--trace-list', env: traces_env, executor: executor).code
    assert_equal "runs/b\nruns/a\n", out.string
  end

  def test_several_trace_folders
    refused(%w[runs/a runs/b], 'several trace folders', env: traces_env)
  end

  def test_different_modes_per_backend
    refused(%w[--tracing-backends ze:full,mpi:minimal app], 'different tracing modes per backend')
  end

  def test_sampling_selection
    refused(%w[--sampling-on --sampling-backends ze app], '--sampling-backends')
    refused(%w[--sampling-on --sampling-backends all:50 app], '--sampling-backends')
  end

  def test_mangled_names
    refused(%w[--summary-mangled-names app], '--summary-mangled-names')
  end

  def test_nothing_to_do
    refused(%w[--summary-off app], '--summary-off without --timeline')
  end

  def test_save_that_does_not_match_the_reports
    refused(%w[--trace-save-raw=runs/r app], '--trace-save-raw together with a summary')
    refused(%w[--trace-save-interval=runs/i app], '--trace-save-interval together with a summary')
    refused(%w[--timeline=t.pftrace --trace-save-interval=runs/i app], 'a summary and a timeline')
    refused(%w[--summary-off --timeline=t.pftrace --trace-save-aggreg=runs/a app], '--trace-save-aggreg together with --timeline')
  end

  def test_several_saves
    refused(%w[--summary-off --trace-save-raw=runs/r --trace-save-aggreg=runs/a app], 'several --trace-save-* flags')
  end

  def test_conversion_of_a_saved_trace
    refused(%w[runs/a --trace-save-aggreg=runs/agg], 'converting a saved trace', env: traces_env)
  end

  def test_summary_and_timeline_of_a_saved_trace
    refused(%w[runs/a --timeline=t.pftrace], 'on a saved trace', env: traces_env)
  end
end
