# frozen_string_literal: true

module Iprof
  # Value types. One class knows how to parse and validate a value, and how to complete it, so the
  # parser, --help and the completion engine never duplicate a value grammar.
  #
  # complete(prefix, env) returns candidates (full words that replace `prefix`) or a directive:
  # :files, :dirs or :none. nospace? says that the candidate is not the end of the word (comma lists).
  module Types
    class Base
      def parse(text)
        text
      end

      def complete(_prefix, _env)
        :none
      end

      def nospace?
        false
      end
    end

    class Enum < Base
      def initialize(values)
        @values = values
      end

      def parse(text)
        return text if @values.include?(text)

        raise UsageError, "'#{text}' is not valid (use #{@values.join(', ')})"
      end

      def complete(prefix, _env)
        @values.select { |v| v.start_with?(prefix) }
      end
    end

    class YesNo < Enum
      def initialize
        super(%w[yes no])
      end

      def parse(text)
        super == 'yes'
      end
    end

    class Int < Base
      def initialize(min: nil)
        @min = min
      end

      def parse(text)
        raise UsageError, "'#{text}' is not a number" unless text.match?(/\A-?\d+\z/)
        raise UsageError, "'#{text}' is below #{@min}" if @min && text.to_i < @min

        text.to_i
      end
    end

    # A file name; '-' is stdout.
    class OutFile < Base
      def parse(text)
        raise UsageError, 'needs a name' if text.empty?

        text
      end

      def complete(_prefix, _env)
        :files
      end
    end

    class NewDir < OutFile
      def complete(_prefix, _env)
        :dirs
      end
    end

    # Comma lists: complete only the last item, keep what was typed before it.
    class List < Base
      def nospace?
        true
      end

      def complete(prefix, env)
        item = prefix.split(',', -1).last.to_s
        head = prefix[0, prefix.length - item.length]
        used = head.split(',').map { |i| i.split(':').first }
        items(item, env, used).map { |c| head + c }
      end

      def parse(text)
        raise UsageError, 'needs a list' if text.empty?

        text.split(',', -1).to_h { |item| parse_item(item) }
      end

      private

      def items(_item, _env, _used)
        []
      end
    end

    # ze,mpi:minimal  -- `all` is a wildcard; an item without a mode gets `default`.
    class BackendModeList < List
      def parse_item(item)
        name, mode = item.split(':', 2)
        raise UsageError, "unknown backend '#{name}' (#{(BACKENDS + ['all']).join(', ')})" unless BACKENDS.include?(name) || name == 'all'
        raise UsageError, "unknown mode '#{mode}' (#{MODES.join(', ')})" if mode && !MODES.include?(mode)

        [name, mode || 'default']
      end

      # {"all"=>"full","mpi"=>"minimal"} -> every backend with its mode (a specific item overrides all)
      def self.expand(parsed)
        base = parsed['all']
        BACKENDS.to_h { |b| [b, parsed[b] || base] }.compact
      end

      private

      def items(item, _env, used)
        name, colon, mode = item.partition(':')
        return MODES.select { |m| m.start_with?(mode) }.map { |m| "#{name}:#{m}" } unless colon.empty?

        (BACKENDS + ['all']).reject { |b| used.include?(b) }.select { |b| b.start_with?(name) }
      end
    end

    # all:2,ze:1 -- how deep to group API calls per backend
    class BackendLevels < List
      def parse_item(item)
        name, n = item.split(':', 2)
        raise UsageError, "expected BACKEND:N, got '#{item}'" unless n
        raise UsageError, "unknown backend '#{name}' (#{(BACKENDS + ['all']).join(', ')})" unless BACKENDS.include?(name) || name == 'all'
        raise UsageError, "'#{n}' is not a number" unless n.match?(/\A\d+\z/)

        [name, n.to_i]
      end

      private

      def items(item, _env, used)
        return [] if item.include?(':')

        (BACKENDS + ['all']).reject { |b| used.include?(b) }.select { |b| b.start_with?(item) }.map { |b| "#{b}:" }
      end
    end

    # ze:50,cxi  or  all,cxi:10 -- the samplers (`all` = every one), each with an optional period in ms
    class SamplerList < List
      def parse_item(item)
        name, ms = item.split(':', 2)
        raise UsageError, "unknown sampling backend '#{name}' (#{(SAMPLERS + ['all']).join(', ')})" unless SAMPLERS.include?(name) || name == 'all'
        raise UsageError, "'#{ms}' is not a period in milliseconds (a number of 1 or more)" if ms && !ms.match?(/\A[1-9]\d*\z/)

        [name, ms&.to_i]
      end

      # nil (option not given) -> every sampler at the default period.
      # {"all"=>nil,"cxi"=>10} -> every sampler, cxi at 10 ms. {"ze"=>50} -> ze only.
      # A specific period overrides the period of `all`; an item without one gets all's, else the default.
      def self.expand(parsed)
        parsed ||= { 'all' => nil }
        chosen = parsed.key?('all') ? SAMPLERS : SAMPLERS & parsed.keys
        base = parsed['all'] || SAMPLING_PERIOD_MS
        chosen.to_h { |b| [b, parsed[b] || base] }
      end

      private

      def items(item, _env, used)
        return [] if item.include?(':')

        (SAMPLERS + ['all']).reject { |b| used.include?(b) }.select { |b| b.start_with?(item) }
      end
    end

    # -1 (all) or 0,1,4
    class RankList < List
      def parse_item(item)
        raise UsageError, "'#{item}' is not a rank" unless item.match?(/\A(-1|\d+)\z/)

        [item.to_i, true]
      end
    end
  end
end
