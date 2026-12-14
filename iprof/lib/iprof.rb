# frozen_string_literal: true

# iprof command line, prototype E.
#
#   argv --Parser--> Request --Resolver--> Plan --Executor--> (THAPI)
#                                 ^
#                  Env (the only lookups of the outside world: traces, PATH, clock, stdin)
#
# Options are declared by features (lib/iprof/features/*.rb). Parser, Help and Completion are all
# generated from that registry, so a new feature is one new file.
module Iprof
  VERSION = '0.1.0-prototype-e'
  ISSUES = 'https://github.com/argonne-lcf/THAPI/issues'
  BACKENDS = %w[mpi omp cl ze cuda hip cxi itt pytorch].freeze
  MODES = %w[minimal default full].freeze
  SAMPLERS = %w[heartbeat ze cxi].freeze
  SAMPLING_PERIOD_MS = 100 # default period; NOTE: confirm against THAPI's own default

  class UsageError < StandardError; end # bad command line -> exit 2

  autoload :Spec,       File.join(__dir__, 'iprof/spec')
  autoload :Types,      File.join(__dir__, 'iprof/types')
  autoload :Request,    File.join(__dir__, 'iprof/parser')
  autoload :Parser,     File.join(__dir__, 'iprof/parser')
  autoload :Targets,    File.join(__dir__, 'iprof/targets')
  autoload :Plan,       File.join(__dir__, 'iprof/plan')
  autoload :Context,    File.join(__dir__, 'iprof/resolver')
  autoload :Resolver,   File.join(__dir__, 'iprof/resolver')
  autoload :Env,        File.join(__dir__, 'iprof/env')
  autoload :Config,     File.join(__dir__, 'iprof/config')
  autoload :Executor,   File.join(__dir__, 'iprof/executor')
  autoload :ThapiExecutor, File.join(__dir__, 'iprof/thapi_executor')
  autoload :NotImplementedYet, File.join(__dir__, 'iprof/thapi_executor')
  autoload :Help,       File.join(__dir__, 'iprof/help')
  autoload :Completion, File.join(__dir__, 'iprof/completion')
  autoload :CLI,        File.join(__dir__, 'iprof/cli')

  # The DSL entry point used by every file in features/.
  def self.feature(name, &block)
    Spec.add(name, &block)
  end

  # Load every feature. NOTE: an explicit list of the feature files would start slightly faster.
  def self.load_features
    Dir[File.join(__dir__, 'iprof/features/*.rb')].sort.each { |f| require f }
  end
end

Iprof.load_features
