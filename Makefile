# TODO: figure out better way to handle these "magic" locations
XCTEST = $(PWD)/.build/out/Products/Debug/MorkAndMIDITests.xctest/Contents/MacOS/MorkAndMIDITests
LLVM_COV_ARGS = -instr-profile .build/debug/codecov/default.profdata -ignore-filename-regex='.build/|Tests/'

COV_DIR = $(PWD)/coverage
COV = $(COV_DIR)/coverage.txt
PCT = $(COV_DIR)/percentage.txt

default: report

report: $(PCT)
	@if [[ -n "$$GITHUB_ENV" ]]; then \
	  echo "PERCENTAGE=$$(< $(PCT))" >> $$GITHUB_ENV; \
	fi

$(PCT): $(COV)
	@awk '{c=$$4} END {print c}' < $(COV) > $(PCT)
	@cat $(PCT)

$(COV): $(XCTEST)
	-mkdir -p "$(COV_DIR)"
	xcrun llvm-cov report $(XCTEST) $(LLVM_COV_ARGS) > $(COV)
	@cat $(COV)

$(XCTEST): clean
	swift test --enable-code-coverage

clean:
	rm -rf $(COV_DIR) .build

.PHONY: build test coverage clean
