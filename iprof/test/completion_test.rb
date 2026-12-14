# frozen_string_literal: true

require_relative 'test_helper'

# Table-driven: words typed after `iprof` (last = being typed) -> [directive, candidates].
class CompletionTest < Minitest::Test
  ENV_ = FakeEnv.new(traces: ['runs/a'])

  def q(*words, env: ENV_)
    Iprof::Completion::Engine.query(words, env)
  end

  def test_option_names
    assert_equal :words, q('--sum').first
    assert_equal %w[--summary --summary-json --summary-off --summary-extended --summary-kernel-details
                    --summary-mangled-names --summary-name-width --summary-backends-levels].sort,
                 q('--sum').last.sort
  end

  def test_given_options_are_not_offered_again
    refute_includes q('--summary-json', '--summary-j').last, '--summary-json'
  end

  def test_mode_hides_options_of_the_other_mode
    refute_includes q('--trace-save-raw', '--trace-l').last, '--trace-last'
    refute_includes q('--trace-last', '--tracing').last, '--tracing-ranks'
  end

  def test_enum_value_after_space_and_equals
    assert_equal [:words, %w[bash]], q('--completion', 'b')
    assert_equal [:words, %w[--completion=zsh]], q('--completion=z')
  end

  def test_yes_no
    assert_equal [:words, %w[yes no]], q('--tracing-profile', '')
  end

  def test_backend_lists_with_modes
    assert_equal :nospace, q('--tracing-backends', 'ze,mp').first
    assert_equal ['ze,mpi'], q('--tracing-backends', 'ze,mp').last
    assert_equal %w[ze:minimal], q('--tracing-backends', 'ze:mi').last
    assert_equal %w[--tracing-backends=all:full], q('--tracing-backends=all:f').last
    assert_equal %w[mpi:minimal], q('--tracing-backends', 'all:full,mpi:mi').last.map { |c| c.sub('all:full,', '') }
  end

  def test_sampler_lists
    assert_equal ['ze:50,cxi'], q('--sampling-on', '--sampling-backends', 'ze:50,c').last
    assert_equal [], q('--sampling-on', '--sampling-backends', 'ze:5').last
    refute_includes q('--sampling-on', '--sampling-backends', 'ze,').last, 'ze,ze'
  end

  def test_used_backends_are_not_repeated
    refute_includes q('--tracing-backends', 'ze,').last, 'ze,ze'
  end

  def test_levels_offer_backend_colon
    assert_equal ['all:'], q('--summary-backends-levels', 'al').last
  end

  def test_paths
    assert_equal [:files, []], q('--timeline=')
    assert_equal [:dirs, []], q('--trace-save-raw=')
    assert_equal [:files, []], q('--timeline=', env: ENV_) # optional value only after '='
  end

  def test_bare_optional_does_not_take_the_next_word
    assert_equal :command, q('--timeline', '').first
  end

  def test_program_position_and_command
    assert_equal [:command, []], q('')
    assert_equal [:command, []], q('--', '')
    assert_equal ['offset 2', []], q('--', 'ls', '-')
    assert_equal ['offset 1', []], q('ls', '-')
  end

  def test_trace_folders_complete_as_dirs
    assert_equal [:dirs, []], q('runs/a', '')
    assert_equal [:dirs, []], q('-', '')
  end

  def test_options_after_trace_folders
    assert_includes q('runs/a', '--tim').last, '--timeline'
    refute_includes q('runs/a', '--tr').last, '--tracing-ranks'
    assert_equal [:dirs, []], q('runs/a', '--timeline', '')
    assert_equal [:words, %w[bash]], q('runs/a', '--completion', 'b')
  end

  def test_value_waiting_option_before_the_program
    assert_equal ['offset 3', []], q('--tracing-ranks', '0', 'ls', '-l')
  end

  def test_unknown_equals_option
    assert_equal [:none, []], q('--nope=')
  end
end
