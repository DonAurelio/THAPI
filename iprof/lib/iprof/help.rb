# frozen_string_literal: true

module Iprof
  # Bare help is written by hand; --help is generated from the option registry.
  module Help
    module_function

    def bare
      <<~TEXT
        iprof - trace and profile AI/ML and ModSim applications
                Programming models: CUDA, HIP, OpenCL, Level Zero, OpenMP, MPI
                Devices: Intel, NVIDIA and AMD GPUs; Slingshot NICs (CXI)

        Usage: iprof [OPTIONS] [--] COMMAND [ARGS...]

        Examples:
          Profile an application (prints a summary):
            iprof ./app --size 100

          Profile an MPI application (iprof goes after mpirun, then --):
            mpirun -n 4 iprof -- ./mpiapp

          Also write a timeline (open it at https://ui.perfetto.dev):
            iprof --timeline ./app
            iprof --timeline=app.pftrace ./app

        To see all options: iprof --help

        Bug? Run with -d and attach the log: #{ISSUES}
      TEXT
    end

    def full(color)
      bold = ->(s) { color ? "\e[1m#{s}\e[0m" : s }
      lines = [bold['Usage:'],
               '  iprof [OPTIONS] [--] COMMAND [ARGS...]    profile a program',
               '  iprof [OPTIONS] TRACE...                  analyze saved traces (one merged output)',
               '  iprof --trace-last | --trace-list', '']
      section(lines, Spec.options.reject(&:advanced), nil, bold)
      section(lines, Spec.options.select(&:advanced), 'Advanced - ', bold)
      lines << "A name for an optional value needs '=': --timeline=t.pftrace ('-' is stdout)."
      lines << "Bug? Run with -d and attach the log: #{ISSUES}"
      lines.join("\n")
    end

    def section(lines, opts, prefix, bold)
      opts.group_by(&:group).each do |group, group_opts|
        lines << bold["#{prefix}#{group}:"]
        group_opts.each { |o| lines << format('  %-44s %s', o.spelling, o.help) }
        lines << ''
      end
    end
  end
end
