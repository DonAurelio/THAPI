# frozen_string_literal: true

module Iprof
  # Every lookup of the outside world. Tests replace it; everything else stays pure.
  class Env
    MARKER = 'thapi_metadata.yaml' # written by today's iprof at the root of a trace folder

    def trace?(path) = File.file?(File.join(path, MARKER))
    def exist?(path) = File.exist?(path)
    def dir?(path) = File.directory?(path)
    def now = Time.now
    def tty? = $stdout.tty?
    def stdin_paths = $stdin.read.split("\n")

    def which(cmd)
      return (File.file?(cmd) && File.executable?(cmd) ? cmd : nil) if cmd.include?('/')

      ENV['PATH'].to_s.split(':').map { |d| File.join(d, cmd) }.find { |f| File.file?(f) && File.executable?(f) }
    end

    def trace_root = File.join(ENV['THAPI_HOME'] || ENV['HOME'].to_s, 'thapi-traces')
    def traces = Dir.glob(File.join(trace_root, '*')).select { |p| trace?(p) }.sort_by { |p| File.mtime(p) }
    def latest = traces.last

    # Sub-directories of `dir`, for completion of trace folders.
    def subdirs(dir) = Dir.glob(File.join(dir.empty? ? '.' : dir, '*')).select { |p| File.directory?(p) }

    # Never overwrite: DATETIME.x.ext, DATETIME.x-1.ext, ...
    def unique(path)
      return path unless exist?(path)

      ext = File.extname(path)
      (1..).lazy.map { |i| "#{path.chomp(ext)}-#{i}#{ext}" }.find { |p| !exist?(p) }
    end
  end
end
