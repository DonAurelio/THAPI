# frozen_string_literal: true

module Iprof
  # TAB completion = a pure Ruby engine + two thin shell scripts. The scripts never mention an option:
  # they call `iprof --complete -- WORDS...` and act on the answer, so new options need no script change.
  module Completion
    autoload :Engine, File.join(__dir__, 'completion/engine')
    autoload :Bash,   File.join(__dir__, 'completion/bash')
    autoload :Zsh,    File.join(__dir__, 'completion/zsh')

    module_function

    def script(shell)
      { 'bash' => Bash::SCRIPT, 'zsh' => Zsh::SCRIPT }.fetch(shell)
    end
  end
end
