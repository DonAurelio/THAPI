# frozen_string_literal: true

require_relative 'test_helper'

class ConfigTest < Minitest::Test
  def test_defaults_are_those_of_the_old_command_line
    c = Iprof::Config.new
    assert_equal 'default', c.tracing_mode
    assert_equal Set[-1], c.traced_ranks
    assert_equal true, c.profile
    assert_equal 80, c.max_name_size
    assert_equal Logger::ERROR, c.debug
    assert_equal true, c.analysis
    assert_equal false, c.archive
    assert_equal false, c.sample
    assert_nil c.timeline
    assert_nil c.analysis_output
    assert_nil c.replay
    assert_nil c.trace_output
  end

  def test_given_values_override_defaults
    c = Iprof::Config.new(backends: %w[mpi:3], backend_names: %w[mpi], json: true, timeline: 't.pftrace',
                          traced_ranks: Set[0, 1], trace_discard: true)
    assert_equal %w[mpi:3], c.backends
    assert_equal %w[mpi], c.backend_names
    assert c.json
    assert_equal 't.pftrace', c.timeline
    assert_equal Set[0, 1], c.traced_ranks
    assert c.trace_discard
    assert_equal 'default', c.tracing_mode
  end

  def test_unknown_field_is_an_error
    e = assert_raises(ArgumentError) { Iprof::Config.new(trace_dicard: true) }
    assert_includes e.message, 'trace_dicard'
  end

  def test_config_is_frozen
    c = Iprof::Config.new
    assert c.frozen?
    assert_raises(FrozenError) { c.instance_variable_set(:@json, true) }
  end

  def test_defaults_are_not_shared_between_instances
    refute_same Iprof::Config.new.traced_ranks, Iprof::Config.new.traced_ranks
    refute_same Iprof::Config.new.backends, Iprof::Config.new.backends
  end

  def test_to_h_has_every_field
    h = Iprof::Config.new(json: true).to_h
    assert_equal Iprof::Config::FIELDS, h.keys
    assert_equal true, h[:json]
  end
end
