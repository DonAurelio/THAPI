# frozen_string_literal: true

module Iprof
  module Completion
    # Native zsh (no bashcompinit). Candidates from the engine are whole words, so compadd -U inserts them
    # as they are. NOTE: written from the zsh manual and not run in a real zsh yet.
    module Zsh
      SCRIPT = <<~'SH'
        _iprof() {
          local -a out
          local directive
          out=("${(@f)$(command "${words[1]}" --complete -- "${(@)words[2,CURRENT]}" 2>/dev/null)}")
          directive=${out[1]}
          shift out
          case $directive in
            words)   compadd -U -Q -- "${out[@]}" ;;
            nospace) compadd -U -Q -S '' -- "${out[@]}" ;;
            files)   _files ;;
            dirs)    _files -/ ;;
            command) _command_names -e; _files ;;
            offset*) local n=${directive#offset }
                     words=("${(@)words[n+1,-1]}"); (( CURRENT -= n )); _normal ;;
          esac
        }
        compdef _iprof iprof
      SH
    end
  end
end
