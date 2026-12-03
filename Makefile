# Build the app with GnuCOBOL and libsodium (brew install gnucobol libsodium).
#
#   make            build public/index.cgi, ./artisan and the test runner
#   make test       build, then run the feature tests
#   make clean      remove everything that was built
#
# Every executable links the whole framework and app, so a controller
# named in routes/web.txt can be CALLed by name at run time.

COBC     ?= cobc
# -free: free-format source. -debug: run-time bounds checks, so a bad
# subscript or substring stops with an error instead of corrupting memory.
# -A passes a flag to the C compiler: UTF-8 bytes in literals (the test
# runner's ✓) are intended.
COBFLAGS ?= -free -debug -A -Wno-invalid-source-encoding
COPYPATH := -I framework/copybooks -I app/Models -I tests -I tests/Fixtures/Models
# libsodium hashes passwords (framework/Hash.cbl). pkg-config, or
# else $HOMEBREW_PREFIX, says where it is; on Linux the linker knows.
LDLIBS   ?= $(shell pkg-config --libs libsodium 2>/dev/null \
              || echo "$${HOMEBREW_PREFIX:+-L$$HOMEBREW_PREFIX/lib} -lsodium")

FRAMEWORK := $(wildcard framework/*.cbl)
APP       := $(wildcard app/Http/Controllers/*.cbl app/Http/Controllers/*/*.cbl \
                       app/Http/Middleware/*.cbl app/Models/*.cbl app/Jobs/*.cbl \
                       app/Console/Commands/*.cbl)
SUITES    := $(sort $(wildcard tests/Feature/*Test.cbl tests/Feature/*/*Test.cbl))
# Programs only the tests use: models, jobs and the like that a suite
# needs but the app does not have
FIXTURES  := $(wildcard tests/Fixtures/*/*.cbl)
COPYBOOKS := $(wildcard framework/copybooks/*.cpy app/Models/*.cpy tests/*.cpy \
                       tests/Fixtures/*/*.cpy)

LIB_OBJS  := $(patsubst %.cbl,build/obj/%.o,$(FRAMEWORK) $(APP))
TEST_OBJS := $(patsubst %.cbl,build/obj/%.o,tests/TestCase.cbl $(FIXTURES) $(SUITES))

SOURCES   := $(FRAMEWORK) $(APP) artisan.cbl public/index.cbl \
             tests/TestCase.cbl tests/TestRunner.cbl $(FIXTURES) $(SUITES)

all: public/index.cgi artisan build/run-tests build/test-suites.txt \
     build/programs.txt build/reserved-words.txt

# Library programs
build/obj/%.o: %.cbl $(COPYBOOKS)
	@mkdir -p $(dir $@)
	$(COBC) $(COBFLAGS) $(COPYPATH) -c -o $@ $<

# Entry points: -x makes cobc emit a C main()
build/main/%.o: %.cbl $(COPYBOOKS)
	@mkdir -p $(dir $@)
	$(COBC) $(COBFLAGS) $(COPYPATH) -x -c -o $@ $<

public/index.cgi: build/main/public/index.o $(LIB_OBJS)
	$(COBC) -x -o $@ $^ $(LDLIBS)

artisan: build/main/artisan.o $(LIB_OBJS)
	$(COBC) -x -o $@ $^ $(LDLIBS)

build/run-tests: build/main/tests/TestRunner.o $(LIB_OBJS) $(TEST_OBJS)
	$(COBC) -x -o $@ $^ $(LDLIBS)

# Test discovery: every tests/Feature/*Test.cbl is a suite, and so is
# every *Test.cbl one folder down (tests/Feature/Auth).
# The lists below are rewritten on every make (they are cheap), so a
# deleted file drops out too, and a file made in the same second as
# the last build still counts: make on macOS compares whole seconds.
build/test-suites.txt: FORCE
	@mkdir -p build
	@printf '%s\n' $(basename $(notdir $(SUITES))) > $@

# Names that make:controller and make:model must not reuse: every
# program in the build (COBOL programs share one namespace) and
# GnuCOBOL's reserved words
build/programs.txt: FORCE
	@mkdir -p build
	@sed -n 's/^ *PROGRAM-ID\. *\([A-Za-z0-9-]*\).*/\1/p' $(SOURCES) > $@

build/reserved-words.txt:
	@mkdir -p build
	@$(COBC) --list-reserved | awk 'NF && $$1 ~ /^[A-Z][A-Z0-9-]*$$/ { print $$1 }' > $@

test: all
	./artisan test

clean:
	rm -rf build public/index.cgi artisan

FORCE:

.PHONY: all test clean FORCE
