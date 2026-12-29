<!-- Open this pull request as a DRAFT while you iterate (Linux checks only).
     Mark it "Ready for review" when it is complete: that starts the full macOS set.
     See CONTRIBUTING.md › "CI and shared macOS runners". -->

## What and why

<!-- What does this change, and why? Link the issue: Fixes #… -->

## How it was tested

<!-- Commands you ran locally (ctest, swift test, build-gui.sh), devices or macOS versions tried. Say what was not tested. -->

## Checklist

- [ ] Builds and tests pass locally (`ctest`, `swift test`); changed C/C++ lines are clang-formatted
- [ ] New logic has unit tests; no test needs a USB device or root unless opt-in
- [ ] User-facing text is localized (C++: English + Chinese; app: all six languages)
- [ ] README / docs / AGENTS.md updated where behavior changed (new pitfalls in AGENTS.md section 7)
- [ ] No new third-party code, or it is in THIRD_PARTY_NOTICES.md
- [ ] The version changes only if this should be released
- [ ] Pushes were batched, and this PR stayed a draft while iterating
- [ ] No new macOS CI jobs or matrix entries (or: the reason is explained below)

## AI assistance

<!-- Was an AI assistant used? For what? (It must follow AGENTS.md.) Write "None" if not. -->
