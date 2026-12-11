# frozen_string_literal: true

module Iprof
  module Completion
    # Works with bash 3.2 (macOS): no mapfile, no associative arrays. Bash splits the word at '=' and ':'
    # while readline replaces only the part after the last one, so each candidate loses the text up to it.
    module Bash
      SCRIPT = <<~'SH'
        _iprof() {
          local line=${COMP_LINE:0:COMP_POINT} raw pre directive c
          local -a w out
          IFS=' ' read -ra w <<<"$line"
          [[ $line == *[[:space:]] ]] && w+=("")
          raw=${w[${#w[@]}-1]}
          pre=${raw%"${raw##*[=:]}"}
          local IFS=$'\n'
          while read -r c; do out+=("$c"); done < <("${w[0]}" --complete -- "${w[@]:1}" 2>/dev/null)
          directive=${out[0]}
          COMPREPLY=()
          case $directive in
            words|nospace)
              for c in "${out[@]:1}"; do COMPREPLY+=("${c#"$pre"}"); done
              if [[ $directive == nospace ]] && type compopt >/dev/null 2>&1; then compopt -o nospace; fi ;;
            files)   COMPREPLY=($(compgen -f -- "${raw#"$pre"}")) ;;
            dirs)    COMPREPLY=($(compgen -d -- "${raw#"$pre"}")) ;;
            command) COMPREPLY=($(compgen -c -- "$raw") $(compgen -f -- "$raw")) ;;
            offset*) if declare -F _command_offset >/dev/null; then _command_offset "${directive#offset }"; fi ;;
          esac
        }
        complete -o filenames -F _iprof iprof
      SH
    end
  end
end
