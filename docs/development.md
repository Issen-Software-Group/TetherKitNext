# Development

## What you need

macOS 15 or later with Xcode 26, and CMake 3.24 or newer. The app itself runs on macOS 14 or later. Release builds use
Xcode 26 and not the macOS 27 SDK ([AGENTS.md](../AGENTS.md#7-known-pitfalls-and-safeguards-do-not-repeat), pitfall 33).

## Building and testing

```bash
./scripts/build-release.sh   # universal app and disk image in dist/, with the C++ tests
TETHERKITNEXT_LIB_DIR=$PWD/build-release/lib swift test --package-path gui
```

More commands, including the thread sanitizer and the benchmarks, are in
[AGENTS.md, section 8](../AGENTS.md#8-common-commands). The source layout is in
[section 3](../AGENTS.md#3-directory-structure).

## Environment variables

| Name | Read by | What it does |
|---|---|---|
| `TETHERKITNEXT_LANG` | The command-line tool and the library | Output language: `en`, `zh` or `auto` |
| `TETHERKITNEXT_ROOT_TESTS` | The C++ tests | `1` also runs the tests that need root (`feth` and BPF) |
| `TETHERKITNEXT_LIB_DIR` | `gui/Package.swift` | Folder with `libtetherkitnext` (default `build/lib`) |
| `TETHERKITNEXT_BUILD_DIR` | The build scripts | C++ build folder |
| `TETHERKITNEXT_MIN_MACOS` | `scripts/build-libusb.sh` | Oldest macOS that libusb supports |
| `TETHERKITNEXT_SIGN_IDENTITY` | The build scripts | Signing identity for a local signed build; unset signs ad hoc |
| `TETHERKITNEXT_DMG_PLAIN` | `scripts/make-dmg.sh` | `1` leaves out the Finder window layout |
| `TETHERKITNEXT_RELEASE_VERSION` | `gui/Scripts/build-gui.sh` | Full version of a release, with its suffix |
| `TETHERKITNEXT_SPARKLE_FEED_URL` | `gui/Scripts/build-gui.sh` | Another update feed, to test updates |
| `SPARKLE_ED_PUBLIC_KEY` | `gui/Scripts/build-gui.sh` | Public update key; unset builds an app that does not update itself |
| `BUILD_NUMBER` | `gui/Scripts/build-gui.sh` | `CFBundleVersion`; set by the workflows |

## Conventions

Code, comments, commits and documents are in English; `firmar.yml` and its script are in Spanish. Commits follow
Conventional Commits. Coding rules, and how to add a text in every language, are in
[AGENTS.md, section 4](../AGENTS.md#4-coding-conventions-enforced-by-clang-tidy).
