#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/speech
cd .build/speech
if ! test -f model.bin; then
  curl -fLsS --retry 2 -o model.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin
fi
echo 'ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb  model.bin' | shasum -a 256 -c -
if ! test -d whisper.cpp-1.8.2; then
  curl -fLsS --retry 2 -o whisper.tar.gz https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v1.8.2
  echo "bcee25589bb8052d9e155369f6759a05729a2022d2a8085c1aa4345108523077  whisper.tar.gz" | shasum -a 256 -c -
  tar xzf whisper.tar.gz
fi
if ! test -x tools/cmake/data/bin/cmake; then
  uv pip install --target ./tools cmake==3.31.6
fi
tools/cmake/data/bin/cmake -S whisper.cpp-1.8.2 -B build -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGGML_METAL_EMBED_LIBRARY=ON -DWHISPER_BUILD_TESTS=OFF -DGGML_OPENMP=OFF -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0
tools/cmake/data/bin/cmake --build build --target whisper-cli -j 6
