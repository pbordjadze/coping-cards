#!/bin/bash
# Builds the two toys (Toys/) as libraries for the iPhone and its simulator, into Toys/lib/. Needs only Rust, so it
# runs on Linux too, where CI's minutes are cheap. `ci/toys.sh device` or `ci/toys.sh simulator` builds just one.
set -e
cd "$(dirname "$0")/../Toys"
export CARGO_NET_GIT_FETCH_WITH_CLI=true
for kind in ${1:-device simulator}; do
  target=aarch64-apple-ios$([ $kind = simulator ] && echo -sim || true)
  cargo build --release --locked --target $target
  mkdir -p lib/$kind
  cp "${CARGO_TARGET_DIR:-target}/$target/release/libtoys.a" lib/$kind/
done
ls -l lib/*
