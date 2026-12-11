# frozen_string_literal: true

module Iprof
  module Completion
    # query(words, env) -> [directive, candidates]. `words` are the words after `iprof`; the last one is
    # the word being typed (maybe empty). Candidates are whole words that replace it.
    #
    # directives: words | nospace (candidates, no space after) | files | dirs | command (a program name
    # or path) | offset N (the command starts at word N: let the shell complete it) | none
    module Engine
      State = Struct.new(:given, :pending, :first_target, :forced_at, :analyze, keyword_init: true)

      module_function

      def query(words, env)
        words = [''] if words.empty?
        cur = words.last
        st = scan(words[0...-1], env)
        return after_command(st, words, env) if st.forced_at || (st.first_target && !st.analyze)
        return values(st.pending.type, cur, env) if st.pending
        return equals_value(cur, env) if cur.start_with?('--') && cur.include?('=')
        return [:words, option_names(cur, st.given, st.analyze)] if cur.start_with?('-') && cur != '-'

        [st.analyze ? :dirs : :command, []]
      end

      # Walk the words before the current one: which options were given, which one still waits for a value,
      # where the program or traces start.
      def scan(before, env)
        st = State.new(given: [], pending: nil, first_target: nil, forced_at: nil, analyze: false)
        before.each_with_index do |w, i|
          if st.pending
            st.pending = nil
          elsif w == '--'
            st.forced_at = i
          elsif w.start_with?('--') then option(st, Spec.by_long[w[2..].split('=', 2).first], !w.include?('='))
          elsif w.start_with?('-') && w.size > 1 then option(st, Spec.by_short[w[1]], w.size == 2)
          else target(st, w, i, env)
          end
          break if st.forced_at || (st.first_target && !st.analyze)
        end
        st
      end

      # Saved traces may be followed by options, so the scan goes on; a program ends it.
      def target(state, word, index, env)
        state.first_target ||= index
        state.analyze = (word == '-' || env.trace?(word)) if state.first_target == index
      end

      def option(state, opt, can_wait)
        return unless opt

        state.given << opt.key
        state.pending = opt if opt.kind == :value && can_wait
      end

      def after_command(st, words, env)
        start = st.forced_at ? st.forced_at + 1 : st.first_target
        return [:command, []] if words.size - 1 == start && st.forced_at
        return [:dirs, []] if !st.forced_at && (words[start] == '-' || env.trace?(words[start]))

        [:offset, start + 1].then { |d, n| ["#{d} #{n}", []] }
      end

      def values(type, text, env, prefix = '')
        result = type.complete(text, env)
        return [result, []] if result.is_a?(Symbol)

        [type.nospace? ? :nospace : :words, result.map { |c| prefix + c }]
      end

      def equals_value(cur, env)
        name, text = cur.split('=', 2)
        opt = Spec.by_long[name[2..]]
        return [:none, []] unless opt&.takes_value?

        directive, candidates = values(opt.type, text, env, "#{name}=")
        [directive, candidates]
      end

      # Long names that fit the line: not given yet, and not from the other mode
      # (a profile-only option hides the analyze-only ones, and the other way round).
      def option_names(cur, given, analyze = false)
        scopes = given.map { |k| Spec.by_key[k].scope }
        hide = []
        hide << :analyze if scopes.include?(:profile)
        hide << :profile if scopes.include?(:analyze) || analyze
        Spec.options.reject { |o| given.include?(o.key) || hide.include?(o.scope) }
            .map { |o| "--#{o.long}" }.select { |n| n.start_with?(cur) }
      end
    end
  end
end
