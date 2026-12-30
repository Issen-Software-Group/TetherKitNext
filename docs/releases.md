# Releases

The version is `VERSION` in `CMakeLists.txt`, and nowhere else.

## Publishing a version

1. `VERSION` in `CMakeLists.txt` must match the version's numbers (`1.3.0` for `1.3.0-beta.6`).
2. Optional: run `firmar.yml` with `solo_compilar` on any branch. It builds and tests, and neither signs nor publishes.
3. The owner runs **Actions › Firmar release** on `main` with the version. Versions with a suffix may also be signed from the branch in `DEVELOPMENT_BRANCH` (`firmar.yml`), an exception the owner approved so that signed betas can be tested before the merge; final versions only from `main`. Update that name when the development branch changes. Jobs: `validar` → `compilar-macos` (project code, no secrets) → `firmar-macos` (secrets, no project code) → `release`.
4. The result is a **draft** with the list of merged pull requests. Write what is new for users at the top of its notes. The run then deletes itself (`borrar-firma.yml`), so its logs do not stay public. The owner checks each file against `SHA256SUMS.txt` and clicks **Publish release**; that creates the tag. A workflow cannot create tags in this repository.
5. A version with a suffix is a prerelease. Every version gets `appcast.xml` (the update feed) once the key below exists. A stable version also gets `TetherKitNext.dmg` (the README's download button); if it lacks either, downloads or installed copies break, so the run fails instead.

Sign only what will be published; test workflow changes with `solo_compilar`. `SIGN_PRERELEASES` in `firmar.yml` says whether versions with a suffix are signed, and the owner decides it. If a signature fails, read why and delete that run by hand.

An agent may start a signature or publish a draft only if the owner asks for it.

## What each version contains

What is specific to this app inside the signing job: the helper and the CLI get explicit identifiers and are checked against the requirement `CodeSigning.swift` enforces; the app is notarized and stapled before it goes into the DMG, because a tethering user may have no internet on first launch; the DMG starts from the built one, to keep its Finder layout.

## Updates

Each version is signed for the updater with the `SPARKLE_ED_PRIVATE_KEY` secret, which only the owner handles. Its
public half is the repository variable `SPARKLE_ED_PUBLIC_KEY`, which the build writes to `SUPublicEDKey` in Info.plist.
It does not change once a version is out. The run stops if the two are not a pair.
