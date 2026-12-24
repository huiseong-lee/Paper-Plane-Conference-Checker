# Paper Plane

A macOS menu bar app (macOS 13 or later) that counts down to paper deadlines in days and hours (e.g., 30d 5h). It covers ICML, SIGGRAPH, SIGGRAPH Asia, ICCV, ECCV, SGP, NeurIPS, ICLR, CVPR, AAAI, and any other conference you want to add.

The app stays out of the Dock and lives in the menu bar (`LSUIElement` in `Info.plist`). It keeps running when you close the window. To quit, use the Quit button in the menu bar panel.

> **Unofficial app.** Paper Plane is not affiliated with or endorsed by any conference or its organizers. Conference names are used only to identify the events. Dates can be wrong or out of date, and those marked "Est." are only estimates, so always check the official site before you submit.

## Build
You need macOS 13 or later and either Xcode 15 or later or its Command Line Tools. Full Xcode is not required, and there are no other dependencies.

1. Install the Command Line Tools if you don't have them:

   ```bash
   xcode-select --install
   ```

2. In the project folder, run the tests, build the app and install it to `/Applications`. If the app is already running, the script quits it and opens the new version:

   ```bash
   ./build.sh install
   ```

3. The first time, open the app yourself:

   ```bash
   open "/Applications/Paper Plane.app"
   ```

To build without installing, run `./build.sh`. The app is created at `build/Paper Plane.app`.

The script picks an SDK that works with your compiler. To choose one yourself, run `SDK=/path/to/MacOSX.sdk ./build.sh`. If you have several Xcode versions, it uses the one selected by `xcode-select`.

The build is signed only for local use. macOS blocks it by default on other Macs that download it, so share the source instead, or sign and notarize the app with an Apple Developer ID.

The minimum macOS version is set in `Resources/Info.plist`.

## Layout
- `Sources/Core`: data model, schedule building and estimates, calendar export, reminder planning (no UI)
- `Sources/App`: one file per screen, plus `Store.swift` (state and saving), `DateSource.swift` (online updates) and `Notifier.swift` (notifications)
- `Sources/App/Compat.swift`: everything that differs between SDK or macOS versions (use `@ViewState` instead of `@State`)
- `Tests`: tests for the core
- `Tools`: app icon and conference catalog generators, SDK check for the build
- `Resources/seed`: built-in data for offline use ([ccf-deadlines](https://github.com/ccfddl/ccf-deadlines), MIT)

## Schedule data
- Edit categories and conferences on the Customize screen. The searchable list starts from `Resources/catalog.json`, which `Tools/catalog.py` generates, and follows ccf-deadlines: each update also adds new conferences and drops removed ones.
- All dates come from ccf-deadlines and update every 12 hours. Only the kinds of dates it lists are shown: abstract, paper, rebuttal, decision and conference opening.
- Until the next edition is announced, the last one is moved to the same weekday and marked "Est."
- Your papers and settings are stored in `~/Library/Application Support/PaperPlane/user.json`.

## License
Paper Plane is released under the [MIT License](LICENSE).

It includes conference data from [ccf-deadlines](https://github.com/ccfddl/ccf-deadlines), Copyright (c) 2021 CCFDDL, also under the MIT License ([full text](Resources/seed/LICENSE-ccf-deadlines.txt)). This covers:
- `Resources/seed`: conference dates, copied from the project
- `Resources/catalog.json`: conference list, generated from the project's data with categories added
- dates the app downloads from the project while it runs

Keep both license files when you redistribute the source or the app.
