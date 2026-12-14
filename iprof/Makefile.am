# The CLI front end of iprof. Installed in $(datadir) (next to xprof.rb), which
# the iprof wrapper already puts on the Ruby $LOAD_PATH.
IPROF_LIB = \
	iprof.rb \
	iprof/cli.rb \
	iprof/completion.rb \
	iprof/completion/bash.rb \
	iprof/completion/engine.rb \
	iprof/completion/zsh.rb \
	iprof/config.rb \
	iprof/env.rb \
	iprof/executor.rb \
	iprof/features/general.rb \
	iprof/features/reports.rb \
	iprof/features/traces.rb \
	iprof/features/tracing.rb \
	iprof/help.rb \
	iprof/parser.rb \
	iprof/plan.rb \
	iprof/resolver.rb \
	iprof/spec.rb \
	iprof/targets.rb \
	iprof/thapi_executor.rb \
	iprof/types.rb

# `make check` runs the minitest files of the CLI (no tracing involved).
TESTS = \
	test/cli_test.rb \
	test/completion_test.rb \
	test/config_test.rb \
	test/env_test.rb \
	test/install_list_test.rb \
	test/spec_contract_test.rb \
	test/thapi_executor_test.rb

TEST_EXTENSIONS = .rb
RB_LOG_COMPILER = $(RUBY)

EXTRA_DIST = lib test/test_helper.rb $(TESTS)

install-data-local:
	@for f in $(IPROF_LIB); do \
	  $(MKDIR_P) "$(DESTDIR)$(datadir)/`dirname $$f`"; \
	  $(INSTALL_DATA) "$(srcdir)/lib/$$f" "$(DESTDIR)$(datadir)/$$f"; \
	done

uninstall-local:
	@for f in $(IPROF_LIB); do rm -f "$(DESTDIR)$(datadir)/$$f"; done
	-@rmdir "$(DESTDIR)$(datadir)/iprof/completion" "$(DESTDIR)$(datadir)/iprof/features" "$(DESTDIR)$(datadir)/iprof" 2>/dev/null
