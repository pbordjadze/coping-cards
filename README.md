# Coping Cards

One iPhone app: photograph a hand-decorated index card, get a clean picture of it, share it, print it
with a QR code, and dress the phone in it (wallpapers and real widgets). The scanning and drawing happen
on the phone; a card leaves it only when it is shared or put online for its QR code.

- `CardKit/`: everything done to pixels, in plain Swift with no Apple framework, so it builds and is
  looked at on Linux. `Detect`, `Clean`, `Flatten` are the web scanner's `scan.js` step for step
  (`compare.sh` in the painting-company copy measures the two against each other); `Ruled` takes printed lines off;
  `Pieces` lifts tape, gems, stickers and lettering off a card; `Decorate` lays them out.
  `cardtool scan|lift|dress` and `sheet.py` show the results as pictures.
- `App/`: the screens. `Shared/`: what a card is and where it is kept (an app group). `Widgets/`: the
  Home Screen widget and the Lock Screen one. The app draws every widget's picture ahead of time.
- `App/Online.swift` puts cards at paulbordjadze.com/cards, with the password from that site.
- `project.yml` makes the Xcode project: `xcodegen generate`, then open `CopingCards.xcodeproj`.
- `.github/workflows/app.yml`: a push builds, tests and pictures every screen in the simulator. Run workflow with
  "Upload" ticked sends a build to TestFlight. macOS minutes are billed in a private repository.

What iOS decides: no app can set a wallpaper or place a widget, so the last taps are the person's.

## Once, before the first upload

1. Repository secrets, the same values as paint-by-number's: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`,
   `APPLE_TEAM_ID`.
2. Run the workflow without Upload: it registers the bundle ids.
3. App Store Connect: a new app with bundle id `com.pbordjadze.copingcards` (the API can't make one).
