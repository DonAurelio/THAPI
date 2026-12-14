# frozen_string_literal: true

require 'minitest/autorun'
require 'stringio'
require_relative '../lib/iprof'

# An Env that sees a fake world: trace folders, commands, directories, a fixed clock.
class FakeEnv < Iprof::Env
  attr_reader :stdin

  def initialize(traces: [], commands: %w[app ls], dirs: %w[. runs], existing: [], stdin: [])
    super()
    @traces = traces
    @commands = commands
    @dirs = dirs
    @existing = existing
    @stdin = stdin
  end

  def trace?(path)
    @traces.include?(path)
  end

  def exist?(path)
    @existing.include?(path)
  end

  def dir?(path)
    @dirs.include?(path)
  end

  def which(cmd)
    (@commands.include?(cmd) || cmd.start_with?('./')) ? "/bin/#{cmd}" : nil
  end

  def now
    Time.new(2026, 1, 2, 3, 4, 5)
  end

  def tty?
    false
  end

  def stdin_paths
    @stdin
  end

  def trace_root
    '/th/thapi-traces'
  end

  # `traces:` is given oldest first, like on disk; listed most recent first.
  def traces
    @traces.reverse
  end

  def latest
    traces.first
  end

  def subdirs(_dir)
    @dirs
  end
end

module Helpers
  Result = Struct.new(:code, :out, :err)

  def cli(*argv, env: FakeEnv.new, executor: nil)
    out = StringIO.new
    err = StringIO.new
    code = Iprof::CLI.run(argv, env: env, executor: executor, out: out, err: err)
    Result.new(code, out.string, err.string)
  end

  def plan(*argv, env: FakeEnv.new)
    Iprof::Resolver.call(Iprof::Parser.parse(argv, env), env)
  end
end
