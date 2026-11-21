# Turf application icon

`Turf.icns` is the macOS icon supplied in `x/icons/Turf-macOS/Turf.icns`.
It contains the supplied resolutions from 16 through 1024 pixels.

The macOS `turf` executable embeds this file and sets its running Dock icon
through `NSApplication.applicationIconImage`, as Pairbond does. No `.app` bundle
or runtime asset directory is needed. This does not set a Finder icon on the
executable or change icons for applications embedding the Turf library.
