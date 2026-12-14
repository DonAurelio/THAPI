# frozen_string_literal: true

# Standard options. Help, version and completion are answered by the CLI before any planning.
Iprof.feature :general do
  option :dry_run, short: 'n', group: 'General',
                   help: 'Show what would run, check paths'
  option :quiet, short: 'q', group: 'General', help: 'Hide notes (trace path, hints)'
  option :debug, short: 'd', group: 'General', help: 'Show internals, write a debug log to attach to bug reports'
  option :help, short: 'h', group: 'General', help: 'Show this help'
  option :version, group: 'General', help: 'Show the version'
  option :no_color, group: 'General', help: 'No colors (also: NO_COLOR in the environment)'
  option :completion, group: 'General', kind: :value, arg: 'SHELL', type: Iprof::Types::Enum.new(%w[bash zsh]),
                      help: 'Print the shell completion script: bash or zsh'

  # The engine needs to know about -d.
  plan do |c|
    c.main[:debug] = c.given?(:debug) if c.mode == :profile || c.mode == :analyze
  end
end
