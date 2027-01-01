#!/bin/bash
# Fetches the part of Paint by Moonlight that paints (its canvas, its bells and its core) at one commit, unchanged, for
# the PaintByMoonlight framework in project.yml. Newer: change the commit, run it again, and see what the Mac says.
set -e
COMMIT=3854ffc168c2922ecb39973a65b147c996a8bdd1
cd "$(dirname "$0")/../Moonlight"
# its shaders need Metal's compiler, which Xcode no longer brings
if command -v xcodebuild > /dev/null && ! xcrun metal --version > /dev/null 2>&1; then xcodebuild -downloadComponent MetalToolchain; fi
[ "$(cat Canvas/commit 2>/dev/null)" = $COMMIT ] && exit 0
APP=App/PaintByNumber SHARED=App/Shared
FILES=(
  $APP/Canvas/{CanvasMode,CanvasRenderer,CanvasScene,CanvasTypes,CanvasView,ExtendedRange,RenderContext}.swift $APP/Canvas/Shaders.metal
  $APP/Model/{PaintingSession,ColorNameText,ZenTemperament+Today}.swift
  $APP/Feedback/{EraSynth,FeedbackEngine,HapticsPlayer,PaintingMelody,SoundPlayer,ToneSynth}.swift
  $SHARED/Canvas/{CanvasAccessibility,DigitAtlas,LineStyle,ReplayProgress}.swift
  $SHARED/Model/{PaintProgress,Background,Log}.swift $SHARED/App/{LineWeight,Sky}.swift
  $SHARED/Features/Paint/{PaintSpeech,SourcePhotoLoader}.swift
)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
git -C "$T" init -q
git -C "$T" remote add origin https://github.com/pbordjadze/paint-by-number
git -C "$T" fetch -q --depth 1 --filter=blob:none origin $COMMIT
git -C "$T" checkout -q $COMMIT -- "${FILES[@]}" $APP/App/Theme.swift Sources/PaintCore
rm -rf Canvas PaintCore/Sources
mkdir -p Canvas PaintCore/Sources
for f in "${FILES[@]}"; do cp "$T/$f" Canvas/; done
cp -R "$T/Sources/PaintCore" PaintCore/Sources/
# of its theme, only the star the canvas draws where paint lands
{ echo "import SwiftUI"; sed -n '/^nonisolated struct Sparkle: Shape {/,/^}/p' "$T/$APP/App/Theme.swift"; } > Canvas/Sparkle.swift
grep -q starPath Canvas/Sparkle.swift
echo $COMMIT > Canvas/commit
