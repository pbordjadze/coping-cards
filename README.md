# Cards by Moonlight

One iPhone app for therapists who make things by hand. Scan a card into a clean, true picture; type a handout or
worksheet on the page it will be; put a set together for a client; send it, print it, or dress a phone in it
(wallpapers and real widgets). Everything happens on the phone; a thing leaves it only when it is shared, or put
online for its QR code.

- `CardKit/`: everything done to pixels, in plain Swift with no Apple framework, so it builds and is looked at on
  Linux. `Detect` finds the card, `Clean` evens the light and keeps coloured paper its colour, `Flatten` is the flat
  look, `Ruled` takes printed lines off, `Art` joins several photos (shine moves, paint doesn't; a blank sheet shows
  the light), `Pieces` lifts tape, gems, stickers and lettering, `Decorate` lays them out.
  `cardtool scan|art|lift|dress` and `sheet.py` show the results as pictures; `arttest.py` measures `Art` against the truth.
- `App/`: the screens. `Theme`, `Moonlight` and `Craft` are the look, which
  is Paint by Moonlight's (iOS's own controls, New York titles, plum, and gold for the moon and stars alone) with this app's tape;
  the blue gem marks favorites and nothing else. The name is written once, in `project.yml`;
  `Handout` is what a page holds, `Templates` the starting points, `HandoutPage` the one view that is typed into,
  printed and sent.
- `Shared/`: what a card is and where it is kept (an app group). `Widgets/`: the Home Screen widget and the Lock
  Screen one. The app draws every widget's picture ahead of time.
- Handouts and clients stay in the app's own folder, unreadable while the phone is locked, and a client's name is
  never on what is sent. People's own photos never go in this repository; `Sample.jpg` is made up.
- `App/Diagram.swift` is the diagrams as plain geometry; `tools/diagrams/look.sh` shows them all without a Mac.
  `App/Faces.swift` is the fonts, `App/PieceView.swift` the tools for one piece of a page.
- `tools/icon.py` draws the icon.
- Three tabs: `App/ShelfView.swift` is the library (everything made, packs, clients), `App/CreateView.swift` where new
  things start, `App/ToolsView.swift` the tools. The rules that keep them one app:
  - Anything made opens in `App/ItemView.swift`, large, with Edit and Favorite at the top. At the foot is the one
    thing it is most for (a tool of the same name, Fill in, or Widget or wallpaper) and beside it Send or print; each opens
    its own screen (`App/UseView.swift`). What is done once goes in the menu. Editing is a step further, and its Done lands back there.
  - Fill in writes on a copy (`Handout.toFill`), so the blank stays blank; on that copy it goes on where it was.
  - `App/Reader.swift` gives a card, a handout or a whole pack the full screen: a tap on the picture, or Look through.
  - Something new opens over Create, and is kept with Done or let go with Cancel; then the library shows it.
  - Packs and clients are one screen, `App/SetView.swift`. A client's name is shown nowhere but there and in Add to.
  - A screen has one main button (`MainLabel`, `.mainButton()`), at its foot (`.foot {}`, which the rest fades under). What only the person can do on
    their phone comes after it, in `StepsView`, never as text on the way.
  - A look is a style for a template and lives in Create; a pack has a purpose and lives in the library.
- `App/TypedCards.swift`: a handout whose type is a card keeps a drawn `SavedCard` under the same id, redrawn as its words
  change, so widgets, wallpapers and codes treat it as any card. Packs, sets and favorites name it by its handout.
- Blanks: lines, table boxes, scales, labels and empty checklist items are all written in right on the page
  (`Block.answers`), and "Next blank" goes through them. One left empty prints blank, to write on by hand.
- `App/Drawn.swift` keeps every picture once it is drawn or read, at the size it is shown. Only the main thread can draw a
  page, so anything new that shows one goes through `Drawn.picture`, never `Press.picture` in a view.
- `App/PacksView.swift`: packs, collections to work from. The app's own templates are the first; people make their own
  from their library and send them as files. `Genre` sorts what is in them by type.
- `App/Parcel.swift`: a `.copingset` file carries cards and handouts to someone else who has the app, finished
  pictures only. It opens in the app, which asks before adding anything.
- `App/Reading.swift` reads what is written on a card, on the phone, to name it and for search. `App/AddMany.swift` takes
  up to 30 photos at once and stops only for the ones whose card isn't plain to see.
- `App/ToolsView.swift`: things to do in the moment (box breathing, five senses). `Shared/Exercise.swift` holds their
  steps, for the app and the widget alike. `Widgets/TurnWidgets.swift`: a pack turned a card at a time, or an exercise a
  step at a time, by tapping; iOS lets a widget move for two seconds at most, so paced breathing is in the app.
- Affirmations: `Shared/Affirmations.swift` is the list (the person's own first), `App/AffirmationsView.swift` the tool,
  `Widgets/AffirmationWidget.swift` the widget that turns to the next with a tap.
- Looks: `App/Looks.swift` draws seven from nothing (the art across a page, its colours and lettering), and `App/LookParts.swift`
  what each makes of a page's plain parts: lines, boxes to tick, headings, scales, tables, the paper and its foot. Both are
  plain geometry, which `tools/looks/look.sh` shows without a Mac; `App/LookPaint.swift` puts it on the screen. Any page can wear
  one, and every template comes in all of them. A colour chosen by hand takes the place of all of a look's own (`Dyes.take`).
- The app's own look, Moonlight, is the first choice. The look chosen at the top of Create is what is begun there is made in;
  screens, sheets and buttons stay Moonlight, and only the page itself wears a look. Each look has Paint by Moonlight's
  crescent and stars in its own hand (`Painter.crescent`, `.star`). **Adding a look**: its case and art in
  `Looks.swift`, then each `switch` the compiler stops at, and the two lists widgets offer (`Wear`, `StepWear`).
- The exercise widgets wear a look too: `App/LookSteps.swift` draws the box and what goes around it, `App/StepFace.swift` shows them.
- `App/Tool.swift`: the tools and the ready-made packs (`Starter`: pages and tools for one purpose, in one look), as data.
  `App/NoiseMaker.swift` makes the sleep sounds, `App/SoundsView.swift` plays them, screen locked or not.
- `Toys/`: whole toys from Terra Forma (the public `terra-incognita`, pinned by commit in `Cargo.toml`), linked as one
  Rust library. Run `ci/toys.sh` before building the app; it works on Linux too, and CI builds it there. Newer toys:
  change the commit, `cargo update`, run it again. Nothing they do goes online.
- Guided meditations: each is one file in `App/Meditations/`, its words, its quiet and what an unseen finger does to its
  toy meanwhile. `App/Guide.swift` leads it, `App/ToyScreen.swift` shows it. **Adding a meditation**: write its file;
  with a toy that is already in, that is all. A new toy also takes its crate in `Toys/Cargo.toml`, its line in `open` in
  `Toys/src/lib.rs`, and a picture in the assets; if its `manifest.json` borrows data (the globe's), copy that into the
  app too. None of it uses the library or the editor, so it could live in an app of its own. To put it in a ready-made pack, name it in `Starter` (`App/Tool.swift`). `tools/meditations/check.sh` checks it all, without a Mac, and `tools/meditations/watch.sh` plays it whole on the real toy, for a sheet
  of pictures, its sound and a count of flashes.
- `Moonlight/`: a meditation can be painted instead (`lake.json`): its toy says `"painting": true`, and its lines name the
  number to fill and how many shapes a breath. The canvas, its bells and its rules are Paint by Moonlight's own code,
  unchanged, fetched at one commit by `ci/moonlight.sh` (run it before `xcodegen generate`) and built as a framework;
  `Painting.swift` is all this app sees of it, and `Seams.swift` answers what that code asks of its app. The picture is drawn
  in code: `tools/moonlight/lake.py`, and `make.sh` turns it into the painting.
- `tools/livewallpaper/`: the moonlit lake as a moving Lock Screen, a Live Photo made without a Mac. `night.py` draws it,
  `pack.py` pairs the still with its film, and says what the Lock Screen is known to take. A test, not in the app.
- `App/Online.swift` puts cards at cards.beauregardhotel.org; the first ones stay at paulbordjadze.com/cards, where their
  printed codes point. `App/CodeView.swift` reads a printed QR code from either and brings its card in.
- `project.yml` makes the Xcode project: `xcodegen generate`, then open `CopingCards.xcodeproj`.
- `.github/workflows/app.yml`: a push builds, tests and pictures every screen in the simulator when the
  commit message has `[mac]`, or with `[mac: lake create]` pictures just those. Run workflow with
  "Upload" ticked sends a build to TestFlight.

What iOS decides: no app can set a wallpaper or place a widget, so the last taps are the person's.

## Once, before the first upload

1. Repository secrets, the same values as paint-by-number's: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`,
   `APPLE_TEAM_ID`.
2. Run the workflow without Upload: it registers the bundle ids.
3. App Store Connect: a new app with bundle id `com.pbordjadze.copingcards` (the API can't make one).
