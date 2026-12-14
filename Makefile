.PHONY: test coverage test-model

# Unpacked sherpa-onnx Omnilingual model, kept outside the repository.
RLP_ASR_MODEL_DIR ?= $(HOME)/.cache/rlp-app-dev/sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-int8-2025-11-12

test:
	flutter test

# Line coverage of hand-written code; generated localisation files are left out.
coverage:
	flutter test --coverage
	@awk -F'[:,]' '/^SF:/ { skip = ($$2 ~ /lib\/l10n\//) } /^LF:/ && !skip { found += $$2 } /^LH:/ && !skip { hit += $$2 } END { if (found == 0) exit 1; printf "Line coverage: %.1f%% (%d of %d lines)\n", 100 * hit / found, hit, found }' coverage/lcov.info

# Transcribes a clip with the real model on the host, then inside the app on a booted iOS simulator.
test-model:
	RLP_ASR_MODEL_DIR=$(RLP_ASR_MODEL_DIR) flutter test test/services/sherpa_transcriber_test.dart
	flutter test integration_test/transcribe_test.dart -d $(DEVICE) --dart-define=RLP_ASR_MODEL_DIR=$(RLP_ASR_MODEL_DIR)
