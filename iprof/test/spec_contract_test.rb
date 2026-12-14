# frozen_string_literal: true

require_relative 'test_helper'

# Generic checks that hold for every option of every feature, present and future.
class SpecContractTest < Minitest::Test
  include Helpers

  def test_every_option_is_complete
    Iprof::Spec.options.each do |o|
      refute_empty o.help.to_s, "--#{o.long} has no help"
      refute_empty o.group.to_s, "--#{o.long} has no group"
      assert_includes %i[flag value optional], o.kind
      assert_includes %i[profile analyze both list], o.scope
      assert o.type, "--#{o.long} takes a value and has no type" if o.takes_value?
      assert o.arg, "--#{o.long} takes a value and has no metavar" if o.takes_value?
    end
  end

  def test_names_are_unique
    longs = Iprof::Spec.options.map(&:long)
    assert_equal longs.uniq, longs
    shorts = Iprof::Spec.options.map(&:short).compact
    assert_equal shorts.uniq, shorts
  end

  def test_only_the_standard_short_flags
    assert_equal %w[d h n q], Iprof::Spec.options.map(&:short).compact.sort
  end

  def test_every_option_is_in_help
    text = Iprof::Help.full(false)
    Iprof::Spec.options.each { |o| assert_includes text, "--#{o.long}" }
  end

  def test_every_option_is_offered_by_completion
    Iprof::Spec.options.each do |o|
      directive, candidates = Iprof::Completion::Engine.query(["--#{o.long[0, 3]}"], FakeEnv.new)
      assert_equal :words, directive
      assert_includes candidates, "--#{o.long}", "--#{o.long} is not completed"
    end
  end

  def test_every_value_option_completes_its_value
    Iprof::Spec.options.select(&:takes_value?).reject { |o| o.type.is_a?(Iprof::Types::Int) }.each do |o|
      word = "--#{o.long}="
      directive, = Iprof::Completion::Engine.query([word], FakeEnv.new)
      refute_equal :none, directive, "--#{o.long}= has no value completion"
    end
  end

  def test_every_option_parses
    Iprof::Spec.options.each do |o|
      argv = case o.kind
             when :flag then ["--#{o.long}"]
             when :optional then ["--#{o.long}=x"]
             else ["--#{o.long}", sample(o)]
             end
      assert Iprof::Parser.parse(argv + ['--', 'app']).given?(o.key), "--#{o.long} does not parse"
    end
  end

  private

  def sample(opt)
    { 'SHELL' => 'bash', 'N' => '3', 'BACKEND:N,...' => 'all:2', 'BACKEND[:MODE],...' => 'ze,mpi:minimal',
      'LIST' => '0,1', 'BACKEND[:MS],...' => 'ze:50,cxi', 'yes|no' => 'no' }.fetch(opt.arg)
  end
end
