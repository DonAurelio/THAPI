# frozen_string_literal: true

require_relative 'test_helper'

# Plan -> option hash of the old engine, with a fake engine: nothing is traced.
class ThapiExecutorTest < Minitest::Test
  include Helpers

  def traces_env
    FakeEnv.new(traces: %w[runs/a runs/b])
  end

  # Runs the CLI with the real executor and a fake engine.
  # Returns [options, command, result]; options and command are nil if the engine was not called.
  def go(*argv, env: FakeEnv.new)
    got = nil
    executor = Iprof::ThapiExecutor.new(engine: ->(options, command) { got = [options, command]; 0 })
    result = cli(*argv, env: env, executor: executor)
    [got&.first, got&.last, result]
  end

  def refused(argv, fragment, env: FakeEnv.new)
    options, _command, r = go(*argv, env: env)
    assert_nil options, "engine ran for: #{argv.join(' ')}"
    assert_equal 2, r.code, argv.join(' ')
    assert_includes r.err, 'not implemented yet (see TODO.MD)'
    assert_includes r.err, fragment
  end

  # --- what a plain run gives

  def test_default_run_is_a_summary_and_nothing_is_kept
    options, command, r = go('app', 'a1')
    assert_equal 0, r.code
    assert_equal %w[app a1], command
    assert options[:analysis]
    assert options[:'trace-discard']
    refute options.key?(:timeline)
    refute options.key?(:'summary-too')
    refute options.key?(:'analysis-output')
    refute options.key?(:'trace-output')
    assert_equal 'default', options[:'tracing-mode']
    assert_equal Set[-1], options[:'traced-ranks']
    assert_equal true, options[:profile]
    assert_equal 80, options[:'max-name-size']
    assert_equal Logger::ERROR, options[:debug]
  end

  def test_every_backend_with_its_default_level
    options, = go('app')
    assert_equal %w[mpi:3 omp:2 cl:1 ze:1 cuda:1 hip:1 cxi:4 itt:5 pytorch:6], options[:backends]
    assert_equal %w[mpi omp cl ze cuda hip cxi itt pytorch], options[:'backend-names']
  end

  def test_dry_run_does_not_call_the_engine
    options, _command, r = go('-n', 'app')
    assert_nil options
    assert_equal 0, r.code
  end

  # --- summary options

  def test_summary_options
    options, = go('--summary-json', '--summary-extended', '--summary-kernel-details',
                  '--summary-name-width', '0', '--summary=out.json', 'app')
    assert options[:json]
    assert options[:extended]
    assert options[:'kernel-verbose']
    assert_equal(-1, options[:'max-name-size'])
    assert_equal 'out.json', options[:'analysis-output']
  end

  def test_summary_name_width
    options, = go('--summary-name-width', '40', 'app')
    assert_equal 40, options[:'max-name-size']
  end

  def test_levels_all_then_specific_then_default
    options, = go('--summary-backends-levels', 'all:2,ze:1', '--tracing-backends', 'ze,pytorch,cl', 'app')
    # the backends come in the order of the CLI list, not the order typed
    assert_equal %w[cl:2 ze:1 pytorch:2], options[:backends]
    assert_equal %w[cl ze pytorch], options[:'backend-names']
    options, = go('--summary-backends-levels', 'mpi:9', '--tracing-backends', 'mpi,ze', 'app')
    assert_equal %w[mpi:9 ze:1], options[:backends]
  end

  # --- tracing options

  def test_ranks_profile_and_debug
    options, = go('--tracing-ranks', '0,1', '--tracing-profile=no', '-d', 'app')
    assert_equal Set[0, 1], options[:'traced-ranks']
    assert_equal false, options[:profile]
    assert_equal Logger::INFO, options[:debug]
  end

  def test_one_mode_for_all_backends
    options, = go('--tracing-backends', 'ze:full,mpi:full', 'app')
    assert_equal 'full', options[:'tracing-mode']
  end

  def test_bare_sampling_is_the_old_switch
    options, = go('--sampling-on', 'app')
    assert_equal true, options[:sample]
    options, = go('app')
    refute options.key?(:sample)
  end

  # --- timeline

  def test_timeline_alone_gives_summary_and_timeline
    options, = go('--timeline=t.pftrace', 'app')
    assert_equal 't.pftrace', options[:timeline]
    assert options[:'summary-too']
    assert options[:'trace-discard']
    assert options[:analysis]
  end

  def test_timeline_without_summary
    options, = go('--summary-off', '--timeline=t.pftrace', 'app')
    assert_equal 't.pftrace', options[:timeline]
    refute options.key?(:'summary-too')
    assert options[:'trace-discard']
    assert options[:analysis]
  end

  # --- saving a trace (the only way to keep one)

  def test_save_aggreg_with_a_summary
    options, = go('--trace-save-aggreg=runs/agg', 'app')
    assert_equal 'runs/agg', options[:'trace-output']
    refute options.key?(:'trace-discard')
  end

  def test_save_aggreg_with_summary_and_timeline_goes_to_aggreg_output
    options, = go('--timeline=t.pftrace', '--trace-save-aggreg=runs/agg', 'app')
    assert_equal 'runs/agg', options[:'aggreg-output']
    refute options.key?(:'trace-output')
    assert options[:'summary-too']
    refute options.key?(:'trace-discard')
  end

  def test_save_interval_with_a_timeline_only
    options, = go('--summary-off', '--timeline=t.pftrace', '--trace-save-interval=runs/i', 'app')
    assert_equal 'runs/i', options[:'trace-output']
    refute options.key?(:'trace-discard')
  end

  def test_save_raw_without_reports
    options, = go('--summary-off', '--trace-save-raw=runs/raw', 'app')
    assert_equal 'runs/raw', options[:'trace-output']
    assert_equal false, options[:analysis]
    refute options.key?(:'trace-discard')
  end

  # --- saved traces

  def test_analyze_a_saved_trace
    options, command, r = go('runs/a', '--summary-json', env: traces_env)
    assert_equal 0, r.code
    assert_equal 'runs/a', options[:replay]
    assert_equal [], command
    assert options[:json]
    refute options.key?(:'trace-discard'), 'a saved trace must never be removed'
  end

  def test_timeline_of_a_saved_trace
    options, = go('runs/a', '--summary-off', '--timeline=t.pftrace', env: traces_env)
    assert_equal 'runs/a', options[:replay]
    assert_equal 't.pftrace', options[:timeline]
    refute options.key?(:'trace-discard')
  end

  def test_trace_last
    options, = go('--trace-last', env: traces_env)
    assert_equal 'runs/b', options[:replay]
  end

  # --- not implemented yet: exit 2, a clear message, the engine does not run

  def test_tracing_off
    refused(%w[--tracing-off app], '--tracing-off')
  end

  def test_trace_list
    refused(%w[--trace-list], '--trace-list')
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
