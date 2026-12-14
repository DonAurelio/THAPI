# frozen_string_literal: true

require_relative 'test_helper'

# Makefile.am installs an explicit list of files: a new file of the CLI must be added to it.
class InstallListTest < Minitest::Test
  LIB = File.expand_path('../lib', __dir__)
  MAKEFILE = File.expand_path('../Makefile.am', __dir__)

  def test_install_list_matches_the_files_of_lib
    listed = File.read(MAKEFILE)[/^IPROF_LIB = (.*?)\n\n/m, 1].to_s.scan(%r{[\w/]+\.rb}).sort
    on_disk = Dir.glob('**/*.rb', base: LIB).sort
    refute_empty listed
    assert_equal on_disk, listed, 'iprof/Makefile.am IPROF_LIB and iprof/lib/**/*.rb differ'
  end
end
