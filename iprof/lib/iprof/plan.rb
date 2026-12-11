# frozen_string_literal: true

module Iprof
  # What iprof will do: an ordered list of actions [[op, {args}], ...], plus messages for the user.
  # The first action is the main one (:profile, :analyze, :list_traces); features add the rest.
  # The Executor has one do_<op> per op, so wiring THAPI never touches the command line.
  class Plan
    attr_reader :mode, :actions, :warnings, :notes

    def initialize(mode)
      @mode = mode
      @actions = []
      @warnings = []
      @notes = []
    end

    def add(op, **args)
      @actions << [op, args]
      args
    end

    def main
      @actions.first&.last
    end

    def ops
      @actions.map(&:first)
    end

    def find(op)
      @actions.find { |o, _| o == op }&.last
    end

    # For --dry-run.
    def lines
      @actions.map { |op, args| format('%-11s %s', op, args.map { |k, v| "#{k}=#{v.inspect}" }.join(' ')) }
    end
  end
end
