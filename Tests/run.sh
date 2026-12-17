#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/speech
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
run_test() {
  local name="$1"
  shift
  swiftc -target "$(uname -m)-apple-macosx15.0" "$@" "Tests/${name}Test.swift" -o ".build/$name-test"
  ".build/$name-test"
}
Tests/InstallTest.sh
run_test CapturePermission Sources/CapturePermission.swift
run_test Teaching Sources/FloatingPanel.swift Sources/Teaching.swift
run_test Index Sources/{Media,Index,Quality,RecordingFiles}.swift
run_test Media Sources/{Media,Quality,Clip,AudioTake,Teaching}.swift
run_test Blur Sources/{Media,Quality,BackgroundBlur}.swift
say -v Mónica -o .build/speech/sample.aiff 'Esta es una prueba de reconocimiento de voz en español para grabar reuniones y tutoriales.'
run_test Transcript Sources/{Media,Quality,Transcript}.swift
