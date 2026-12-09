# HomeRow

A native typing tutor for macOS and Linux (GNUstep): a touch-typing
course from zero, quick tests, and real-text practice.

## GNUstep patches live elsewhere

Fixes to GNUstep itself are not kept here. They live in `../gnustep-patches`,
which this machine's GNUstep projects share. It builds the patched stack
(`Scripts/build-gnustep.sh`) and publishes it as dated releases; this
repository builds no GNUstep. What CI builds on, the stack, FreeCoreData,
UDSVGKit and Sparkle, is pinned in `.github/pins.env`: to move one, edit it
there.

If a bug here turns out to be GNUstep's, work in that repository and read its
`CLAUDE.md` first: reproduce in the docker container, fix, turn the
reproduction into a test in GNUstep's own suite, and push it there — that is
where patches are kept and where they are sent upstream from.

## Testing

GNUstep builds and tests run in docker, and anything that opens a window
needs `xvfb-run -a` (the test bundle's `make check` adds it where there is
no display). The stack's patches are insurance for the gui it ships in the
AppImage rather than fixes it is known to depend on —
`patches/gnustep/README.md` explains which.
