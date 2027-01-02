#!/bin/bash
# Tests the app in a simulator and pictures it into out/ (app.yml), on the newest iPhone Pro there is
# or the one CI_PHONE names.
set -e
mkdir -p out
PHONE=${CI_PHONE:-$(xcrun simctl list devices available -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; print([p['udid'] for r in sorted(d) for p in d[r] if 'iOS' in r and p['name'].startswith('iPhone') and p['name'].endswith('Pro')][-1])")}
# Booted first, so that it stays up for the picture after the tests.
xcrun simctl bootstatus "$PHONE" -b
if [ -n "$ONLY" ]; then
  xcodebuild build -project CopingCards.xcodeproj -scheme CopingCards -destination "id=$PHONE" -derivedDataPath build CODE_SIGN_IDENTITY=- -quiet
  xcrun simctl install "$PHONE" build/Build/Products/Debug-iphonesimulator/CopingCards.app
  for show in shelf $ONLY; do
    xcrun simctl launch --terminate-running-process "$PHONE" com.pbordjadze.copingcards -show $show
    sleep $([ $show = shelf ] && echo 40 || echo 20)
    xcrun simctl io "$PHONE" screenshot out/app-$show.png
  done
  exit
fi
xcodebuild test -project CopingCards.xcodeproj -scheme CopingCards -destination "id=$PHONE" -derivedDataPath build CODE_SIGN_IDENTITY=- -quiet -resultBundlePath tests.xcresult || FAILED=1
# the pictures are worth having even when a test fails
[ -z "$FAILED" ] || xcrun xcresulttool get test-results summary --path tests.xcresult | grep -A3 failureText
xcrun simctl install "$PHONE" build/Build/Products/Debug-iphonesimulator/CopingCards.app
for show in empty shelf card typed reader through fill filled read widget typedwidget wallpaper add pageprint print code send create scan handout dress piece looked lookcard packs starter startersend sample pack emptypack clients client exercises box senses affirmations sounds bay minarets bayguide minaretsguide jellyfish jellyfishguide lake lakeguide lakefree lakedone fillin; do
  xcrun simctl launch --terminate-running-process "$PHONE" com.pbordjadze.copingcards -show $show
  # the first one with things in it also makes them
  sleep $([ $show = shelf ] && echo 40 || { [[ $show = lake* ]] && echo 20; } || { [[ $show = *guide ]] && echo 13 || echo 9; })
  xcrun simctl io "$PHONE" screenshot out/app-$show.png
done
# Create with each look chosen, and the page editor in it
i=0
for look in "Cut paper" "Brush and ink" "Glowing bay" "Mid-century" "Colored pencil" "Engraved" "Minarets"; do
  i=$((i + 1))
  for show in create edit lookdress; do
    xcrun simctl launch --terminate-running-process "$PHONE" com.pbordjadze.copingcards -show $show -createLook "$look"
    sleep 7
    xcrun simctl io "$PHONE" screenshot out/worn-$i-$show.png
  done
done
xcrun simctl ui "$PHONE" appearance dark
for show in shelf card handout reader emptypack create exercises; do
  xcrun simctl launch --terminate-running-process "$PHONE" com.pbordjadze.copingcards -show $show
  sleep 9
  xcrun simctl io "$PHONE" screenshot out/night-$show.png
done
# large text, where words run out of room first
xcrun simctl ui "$PHONE" appearance light
xcrun simctl ui "$PHONE" content_size accessibility-large
for show in shelf card typed pack create; do
  xcrun simctl launch --terminate-running-process "$PHONE" com.pbordjadze.copingcards -show $show
  sleep 9
  xcrun simctl io "$PHONE" screenshot out/large-$show.png
done
xcrun simctl ui "$PHONE" content_size large
[ -z "$FAILED" ]
