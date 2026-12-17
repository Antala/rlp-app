.PHONY: test coverage pack test-model test-sync test-acceptance no-workspace-refs

# Unpacked sherpa-onnx Omnilingual model, kept outside the repository.
RLP_ASR_MODEL_DIR ?= $(HOME)/.cache/rlp-app-dev/sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-int8-2025-11-12

test: no-workspace-refs
	flutter test

# Line coverage of hand-written code; generated localisation files are left out.
coverage:
	flutter test --coverage
	@awk -F'[:,]' '/^SF:/ { skip = ($$2 ~ /lib\/l10n\//) } /^LF:/ && !skip { found += $$2 } /^LH:/ && !skip { hit += $$2 } END { if (found == 0) exit 1; printf "Line coverage: %.1f%% (%d of %d lines)\n", 100 * hit / found, hit, found }' coverage/lcov.info

# Zips packs/$(PACK) into build/packs/$(PACK).zip, with pack.json and the files it lists only.
pack:
	dart run tool/pack.dart $(PACK)

# Transcribes a clip with the real model on the host, then inside the app on a booted iOS simulator.
test-model:
	RLP_ASR_MODEL_DIR=$(RLP_ASR_MODEL_DIR) flutter test test/services/sherpa_transcriber_test.dart
	flutter test integration_test/transcribe_test.dart -d $(DEVICE) --dart-define=RLP_ASR_MODEL_DIR=$(RLP_ASR_MODEL_DIR)

# Joins a running backend from a booted iOS simulator, uploads two speakers and withdraws one.
# JOIN is the text the backend's `enrol` command prints.
test-sync:
	flutter test integration_test/sync_test.dart -d $(DEVICE) --dart-define=RLP_JOIN='$(JOIN)'

# The end-to-end acceptance against a running backend; the test waits on files in HANDSHAKE, as its doc comment says.
test-acceptance:
	flutter test integration_test/sync_test.dart -d $(DEVICE) --dart-define=RLP_JOIN='$(JOIN)' --dart-define=RLP_HANDSHAKE=$(HANDSHAKE)

# The public repositories never name the private planning workspace. The name is split so that this file does not.
no-workspace-refs:
	@! git grep -n -i "rlp-""software"
