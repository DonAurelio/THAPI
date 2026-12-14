# frozen_string_literal: true

require_relative 'test_helper'
require 'tmpdir'
require 'fileutils'

# The real Env on a scratch THAPI_HOME.
class EnvTest < Minitest::Test
  def with_home
    Dir.mktmpdir('iprof_env') do |home|
      old = ENV['THAPI_HOME']
      ENV['THAPI_HOME'] = home
      yield home, Iprof::Env.new
    ensure
      ENV['THAPI_HOME'] = old
    end
  end

  def make_trace(root, name, age)
    dir = File.join(root, name)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, 'thapi_metadata.yaml'), "---\n:type: lttng\n")
    t = Time.now - age
    File.utime(t, t, dir)
    dir
  end

  def test_traces_most_recent_first
    with_home do |home, env|
      root = File.join(home, 'thapi-traces')
      old = make_trace(root, 'thapi-old', 300)
      new = make_trace(root, 'thapi-new', 10)
      mid = make_trace(root, 'thapi-mid', 100)
      FileUtils.mkdir_p(File.join(root, 'not-a-trace'))
      assert_equal [new, mid, old], env.traces
      assert_equal new, env.latest
    end
  end

  def test_no_traces
    with_home do |_home, env|
      assert_empty env.traces
      assert_nil env.latest
    end
  end
end
