# Testing

How to run the tests is in [development.md](development.md#building-and-testing). When each one runs in CI is in
[AGENTS.md, section 10](../AGENTS.md#101-what-runs-when-implemented-in-the-workflows-keep-it-this-way).

## Tested

| What | With | Where |
|---|---|---|
| Driver, protocol and C interface | C++ unit tests, no device needed | CI: macOS 15 and 26 (Apple silicon), macOS 15 (Intel), macOS 27 |
| Virtual interface and packet path | The same tests as root | CI, same systems |
| Lock-free queues | ThreadSanitizer | CI: macOS 26 |
| App logic, texts in six languages, update channels, uninstall plan | Swift unit tests | CI: macOS 26 |
| Installing the disk image | Smoke test | CI: macOS 15 on Intel |
| Real traffic | iQOO Z10x, Android 15, USB 2.0 | [Results](../AGENTS.md#64-verified-real-device-end-to-end-android-usb-tethering) |

GitHub's Macs have SIP disabled, so anything that depends on it needs a normal Mac.

## Not tested

These need a Mac with a signed build. A simulation or a successful build does not count.

- Signing and notarizing with `firmar.yml`.
- Updating from one signed version to the next, and changing between stable and development versions.
- Upgrading from 1.2.0: settings kept, previous background component stopped, new one approved.
- Uninstalling from Settings: that nothing listed in
  [App architecture](GUI-ARCHITECTURE.md) is left behind.
- Processor use with only the menu bar item visible.

Open questions about the driver are in
[AGENTS.md, section 6.3](../AGENTS.md#63-completed--open-verification-items).
