#!/bin/bash
# Checks every meditation (App/Meditations/*.json) without a Mac: it reads, its toy and picture exist, and its hand
# stays on the screen and in time. Needs Swift 6.
set -e
cd "$(dirname "$0")/../.."
out=$(mktemp -d)
swiftc -parse-as-library App/Meditation.swift tools/meditations/check.swift -o "$out/check"
"$out/check" "$PWD"
