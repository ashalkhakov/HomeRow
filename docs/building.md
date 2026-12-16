# Building HomeRow

## macOS

Xcode 15 or later, with the XCFrameworks of Sparkle,
[UDSVGKit](https://github.com/ashalkhakov/UDSVGKit),
[FreeCloudKit](https://github.com/ashalkhakov/FreeCloudKit) and
[ODataKit](https://github.com/ashalkhakov/ODataKit) in `.deps/`
at the versions `.github/pins.env` names (gnustep-release-actions'
`scripts/deps.sh apple` fetches them). Open `HomeRow.xcodeproj`, or:

```sh
xcodebuild -project HomeRow.xcodeproj -scheme HomeRow build
xcodebuild -project HomeRow.xcodeproj -scheme HomeRow test
```

### Syncing: the server

Results sync by CloudKit, through Core Data's `NSPersistentCloudKitContainer`
(`HRSync`, `HRResultStore`). The CloudKit is
[FreeCloudKit](https://github.com/ashalkhakov/FreeCloudKit)'s, on macOS and
on GNUstep alike: the same API over a server of one's own
(`HRCloudKit.h` chooses it).

A FreeCloudKit server has to be given HomeRow's data model once, and again
when a new version of HomeRow adds to it. Any of these does it:

- the server's admin app: deploy `HomeRow.momd`, which is in HomeRow's
  resources, to the container `iCloud.org.homerow.HomeRow`;
- `fcltool deploy`, with the same two;
- HomeRow itself, with syncing on and somebody signed in who may manage the
  container: `HomeRow -HRInitializeCloudKitSchema YES`.

`HRServerSyncTests` sync two stores through a real server. They use the
`fcl-serve` on the `PATH`, which FreeCloudKit's `make install` puts there on
GNUstep. On macOS, say where it is:

    TEST_RUNNER_HR_FCL_SERVE=<path>/fcl-serve make -f Makefile.apple check

With no `fcl-serve` they say so and test nothing.

### Syncing through iCloud instead

The same code runs on Apple's CloudKit. macOS starts an app that asks for
iCloud only if a developer team signed it, so this is a build of its own:

    make -f Makefile.apple icloud ICLOUD_TEAM=<team id>

It takes a membership of the Apple Developer Program. The first time, Xcode
registers the app `org.homerow.HomeRow` and the container
`iCloud.org.homerow.HomeRow` with the team; those names are one team's only,
so a fork changes them (`HomeRow-iCloud.entitlements`, `HRSync`, the bundle
identifier). Then run the app, turn on Sync in Preferences, and do the same on
a second Mac.

After a change of the data model, have CloudKit's development environment make
every field, then deploy it to production in the
[CloudKit Console](https://icloud.developer.apple.com):

    build/DerivedData/Build/Products/Debug/HomeRow.app/Contents/MacOS/HomeRow -HRInitializeCloudKitSchema YES

A field or record type that is in production stays there: a later model only
adds. What the model must be like for CloudKit is tested (`HRSyncTests`).

## GNUstep

HomeRow targets one GNUstep: **clang, libobjc2, the gnustep-2.0 ABI, ARC**,
built from source. Distribution packages (gcc runtime, no ARC) are not
supported; on Linux, use the AppImage unless you are developing.

The stack is gnustep-patches': libobjc2, libdispatch, tools-make, libs-base,
libs-gui (with its patches), libs-back, the Eau theme and tools-xctest.
Either unpack the release CI builds on (`.github/pins.env`'s
`GNUSTEP_PATCHES_VERSION`: an archive for Ubuntu 22.04 that unpacks into
`/opt/gnustep`), or build the same stack on your own machine
with its `Scripts/build-gnustep.sh` (the apt packages it needs are in
`Scripts/packages-ubuntu.txt` beside it). On top of it,
[FreeCoreData](https://github.com/ashalkhakov/FreeCoreData) at the release
`.github/pins.env` names (`FREECOREDATA_VERSION`: its archive unpacks into
`/opt/gnustep`, or build it from source at that tag), and
[UDSVGKit](https://github.com/ashalkhakov/UDSVGKit), which draws the hands,
likewise (`UDSVGKIT_VERSION`); `libsqlite3-dev` from apt. For syncing,
ODataKit (its Server part) and FreeCloudKit, installed the same way; where
they are missing, HomeRow is built without it (`freecloudkit.make`).

```sh
# in gnustep-patches, once (about half an hour)
PREFIX=$HOME/gnustep Scripts/build-gnustep.sh

. $HOME/gnustep/System/Library/Makefiles/GNUstep.sh
(cd ../FreeCoreData && make && make install \
  && make -C Tools/momc && make -C Tools/momc install)
(cd ../UDSVGKit && make && make install)
make                                       # the app and the test bundle
make check                                 # run the tests
openapp ./HomeRow/HomeRow.app
```

`HR_SMOKE_TEST=1` makes the app check its own outlets, type a ten-word test,
save the result and exit 0 — CI runs the packaged AppImage and the macOS
app that way.


## The Xcode project and the GNUmakefiles

Both build the same sources. The GNUmakefiles pick `Engine/*.m` and the
tests up with wildcards; `HomeRow.xcodeproj` lists files one by one, so a
source added on Linux has to be added there too — `make check` (on
both, `Scripts/check-sources.sh`) first checks that every `.m` (and each of
Oniguruma's compiled `.c` files) is in the project. Resources that are whole folders (`Languages`, `Layouts`,
`Lessons`, `Code`, `Themes`) are folder references: new packs need no
project change.

## CI and packaging

One workflow, `.github/workflows/build.yml`, calls gnustep-release-actions'
`linux.yml` and `macos.yml`, the same as every repository's, on every push
and `v*` tag. They fetch what `.github/pins.env` names (the GNUstep stack,
FreeCoreData, UDSVGKit, Sparkle) and build HomeRow the familiar way: on Linux `make`,
`make check` and `make install`; on the Mac `Makefile.apple` (the universal
Release build and its macOS 12 floor, `check`, `install`, and `installcheck`,
the smoke test). Every run uploads the unsigned Mac zip and the AppImage as
artifacts, named for the app and version (`HomeRow-macOS-0.0.0-build57`,
`HomeRow-0.0.0-build57-x86_64`) and kept two weeks; the version is stamped
by gnustep-release-actions' `stamp-version.sh`. A tag is also released
([releasing.md](releasing.md)).

`HomeRow-<version>-x86_64.AppImage` is made by gnustep-release-actions'
`appimage`, the same as every app's image: the app (`make install`), the GNUstep libraries and bundles it needs,
DejaVu and Liberation fonts, the Eau theme, the shared launcher (`AppRun`)
and an opener, installed as `open` and `xdg-open` in the image's GNUstep
tools directory: `NSWorkspace` looks there before `$PATH`, and would
otherwise find nothing to open the project link in the Info panel with. Its
name has no "Linux" in it: AppImage asks names not to. The image is then run
on a clean Ubuntu 22.04 with no GNUstep and no fonts (`Scripts/appimage-smoke.sh`), so
an image that only works on the build machine fails there. The macOS app is
tested by `make -f Makefile.apple installcheck`; for a tag, again once signed.
