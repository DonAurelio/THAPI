# frozen_string_literal: true

require 'did_you_mean'
require 'optparse'

module Iprof
  # opts: {key => value}  (:flag => true, :optional => :default or the name, :value => parsed value)
  # targets: everything after the options (program and its arguments, or trace folders)
  # forced: `--` was given. bare: the optional-value option typed right before the first target.
  Request = Struct.new(:opts, :targets, :forced, :bare, keyword_init: true) do
    def given?(key)
      opts.key?(key)
    end
  end

  # Long names are looked up exactly (no abbreviations).
  # NOTE: this overrides an OptionParser internal; re-check on Ruby upgrades.
  class ExactOptionParser < OptionParser
    def complete(typ, opt, icase = false, *pat)
      return super unless typ == :long

      [search(:long, opt) || raise(InvalidOption, opt)]
    end
  end

  # argv -> Request, built from the option registry. `order!` stops at `--` or at the first word that is
  # not an option: the rest is the program (or the traces). An optional value declared as `--x[=V]` is
  # taken only with `=`, so a bare flag never swallows the next word.
  module Parser
    module_function

    def parse(argv, env = Env.new)
      argv = argv.dup
      opts = {}
      orig = argv.dup
      op = ExactOptionParser.new
      Spec.options.each do |o|
        arg = { flag: '', value: ' VALUE', optional: '[=VALUE]' }.fetch(o.kind)
        op.on(*[(o.short && "-#{o.short}"), "--#{o.long}#{arg}"].compact) { |v| record(opts, o, v) }
      end
      begin
        op.order!(argv)
      rescue OptionParser::InvalidOption => e
        raise UsageError, unknown(e.args.first.split('=').first)
      rescue OptionParser::ParseError => e
        raise UsageError, e.message
      end
      used = orig[0, orig.size - argv.size]
      forced = used.include?('--')
      # Saved traces: options may also follow them (iprof runs/a runs/b --timeline).
      argv = permute(op, argv) if !forced && argv.first && (argv.first == '-' || env.trace?(argv.first))
      last = used.last.to_s[/\A--(.+)\z/, 1]
      bare = Spec.by_long[last] if last
      bare = nil unless bare&.kind == :optional
      Request.new(opts: opts, targets: argv, forced: forced, bare: bare)
    end

    def permute(op, argv)
      op.permute!(argv)
    rescue OptionParser::InvalidOption => e
      raise UsageError, unknown(e.args.first.split('=').first)
    rescue OptionParser::ParseError => e
      raise UsageError, e.message
    end

    def record(opts, opt, val)
      case opt.kind
      when :flag then opts[opt.key] = true
      when :optional then opts[opt.key] = val.nil? ? :default : parse_value(opt, val)
      else
        raise UsageError, "--#{opt.long} given twice" if opts.key?(opt.key)

        opts[opt.key] = parse_value(opt, val)
      end
    end

    def parse_value(opt, val)
      opt.type.parse(val)
    rescue UsageError => e
      raise UsageError, "--#{opt.long}: #{e.message}"
    end

    def unknown(name)
      guess = DidYouMean::SpellChecker.new(dictionary: Spec.by_long.keys.map { |k| "--#{k}" }).correct(name).first
      "unknown option #{name}." + (guess ? " Did you mean #{guess}?" : '')
    end
  end
end
