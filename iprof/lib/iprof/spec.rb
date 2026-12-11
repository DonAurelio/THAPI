# frozen_string_literal: true

module Iprof
  # One option. kind: :flag | :value (--x V or --x=V) | :optional (--x or --x=V, a name only with '=').
  # scope: :profile | :analyze | :both. advanced: listed under "Advanced options" in --help.
  Opt = Struct.new(:key, :short, :long, :arg, :kind, :type, :scope, :advanced, :group, :help, :feature,
                   keyword_init: true) do
    def flag?
      kind == :flag
    end

    def takes_value?
      kind != :flag
    end

    def spelling
      name = short ? "-#{short}, --#{long}" : "--#{long}"
      { flag: name, value: "#{name} #{arg}", optional: "#{name}[=#{arg}]" }.fetch(kind)
    end
  end

  # A feature groups options with the rules and plan steps that belong to them.
  # Rules and plans receive a Context (see resolver.rb).
  class Feature
    attr_reader :name, :options, :rules, :plans

    def initialize(name)
      @name = name
      @options = []
      @rules = []
      @plans = []
    end

    def option(key, group:, help:, long: key.to_s.tr('_', '-'), short: nil, arg: nil, kind: :flag,
               type: nil, scope: :both, advanced: false)
      raise ArgumentError, "--#{long}: #{kind} needs arg and type" if kind != :flag && (arg.nil? || type.nil?)

      @options << Opt.new(key: key, short: short, long: long, arg: arg, kind: kind, type: type, scope: scope,
                          advanced: advanced, group: group, help: help, feature: name)
    end

    def rule(&block)
      @rules << block
    end

    def plan(&block)
      @plans << block
    end
  end

  # The registry of features. Everything else (parser, help, completion) reads it.
  module Spec
    @features = []

    class << self
      attr_reader :features

      def add(name, &block)
        feature = Feature.new(name)
        feature.instance_eval(&block)
        @features << feature
        @options = nil
      end

      def options
        (@options ||= @features.flat_map(&:options))
      end

      def by_long
        options.to_h { |o| [o.long, o] }
      end

      def by_key
        options.to_h { |o| [o.key, o] }
      end

      def by_short
        options.select(&:short).to_h { |o| [o.short, o] }
      end
    end
  end
end
