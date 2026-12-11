# frozen_string_literal: true

module Iprof
  # What a feature's rule and plan blocks see. Small on purpose: features never touch argv or the disk.
  class Context
    attr_reader :req, :env, :targets, :mode, :plan

    def initialize(req, env, targets, plan)
      @req = req
      @env = env
      @targets = targets.items
      @mode = targets.mode
      @plan = plan
    end

    def opt(key)
      req.opts[key]
    end

    def given?(key)
      req.opts.key?(key)
    end

    def main
      plan.main
    end

    def add(op, **args)
      plan.add(op, **args)
    end

    def warn(msg)
      plan.warnings << msg
    end

    def note(msg)
      plan.notes << msg
    end

    def fail!(msg)
      raise(UsageError, msg)
    end

    def stamp
      @stamp ||= env.now.strftime('%Y-%m-%d_%H-%M-%S')
    end

    # Destination of a report: unset (not asked), a bare flag (DATETIME.name, never overwritten), or the given name.
    def dest(key, default_name, unset)
      value = opt(key)
      return unset if value.nil?
      return env.unique("#{stamp}.#{default_name}") if value == :default

      dir = File.dirname(value)
      fail!("directory '#{dir}' does not exist") unless value == '-' || env.dir?(dir)
      value
    end
  end

  # Request -> Plan: choose the mode, check that every option fits it, then let each feature
  # check its rules and add its actions.
  module Resolver
    module_function

    def call(req, env)
      targets = Targets.resolve(req, env)
      plan = Plan.new(targets.mode)
      return plan if targets.mode == :help

      plan.add(main_op(targets.mode), **main_args(targets, env))
      ctx = Context.new(req, env, targets, plan)
      check_scopes(req, targets.mode)
      Spec.features.each { |f| f.rules.each { |r| r.call(ctx) } }
      Spec.features.each { |f| f.plans.each { |p| p.call(ctx) } }
      plan
    end

    def main_op(mode)
      { profile: :profile, analyze: :analyze, list: :list_traces }.fetch(mode)
    end

    def main_args(targets, env)
      case targets.mode
      when :profile then { program: targets.items }
      when :analyze then { traces: targets.items }
      else { traces: env.traces }
      end
    end

    # `--tracing-ranks` with traces, `--trace-last` with a program, ...
    def check_scopes(req, mode)
      return if mode == :list

      req.opts.each_key do |key|
        opt = Spec.by_key[key]
        next if %i[both].include?(opt.scope) || opt.scope == mode

        what = { profile: 'when profiling a program', analyze: 'when analyzing saved traces' }.fetch(opt.scope)
        raise UsageError, "--#{opt.long} only applies #{what}"
      end
    end
  end
end
