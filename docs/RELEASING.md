# Releasing

GitHub builds the Android APK and the Windows, Linux and macOS programs for you. Nothing has to be installed on your own machine.

## Make a release

1. On the repository page, open **Releases > Draft a new release**.
2. Under **Choose a tag**, type a new tag such as `v0.2.0` and pick **Create new tag on publish**. The tag must look like `v1.2.3` (a suffix such as `-rc.1` is fine). Anything else stops the build before it starts.
3. Write the notes and press **Publish release**.

The **Build and release** workflow (Actions tab) then runs, and when it finishes it adds five files to the release:

| File | What it is |
|---|---|
| `GenerationalLegacy-android-debug.apk` | The phone build, debug-signed like the APKs sideloaded so far |
| `GenerationalLegacy-windows-x86_64.exe` | One self-contained Windows program, no installer |
| `GenerationalLegacy-linux-x86_64.tar.gz` | The Linux program (64-bit Intel or AMD), in a tar so it stays executable |
| `GenerationalLegacy-macos-universal.zip` | The Mac app, for both Apple Silicon and Intel Macs |
| `SHA256SUMS.txt` | Checksums of the four files above |

The Windows exe and the Mac app take their icon from the project's (`config/icon`, `icon.svg`): their presets' `application/icon` is left empty on purpose, and Godot falls back to it.

If the build fails, the release stays without files. Fix the problem, then use **Re-run all jobs** on the failed run.

## What a build calls itself

Every build has one version, stamped into the runner's copy of the project before anything is exported (`tools/stamp_version.gd`; nothing is committed). It is the tag without the `v` and the workflow's run number, `0.2.0+57`; a build that is not a release has the version in `project.godot` with `-dev` (the weekly Windows build `-weekly`), `0.1.0-dev+57`. The game shows it with the commit it was made from, `0.2.0+57 (351ab1d)`, in About, in an error report, at the start of each session in its error file and as the first line it prints. A run from source says `0.1.0 (run from source)`, and a program you export yourself `0.1.0 (own build)`.

| Where | What it says |
|---|---|
| About, error reports, the log (every platform) | `0.2.0+57 (351ab1d)` |
| Android version name and code | `0.2.0+57` and `57` (the code only goes up) |
| Windows file and product version | `0.2.0.57` |
| macOS version and build | `0.2.0` and `57` |

The base version is `config/version` in `project.godot`; change it there and in the presets' version lines together (`tests/test_game_version.gd` holds them to each other).

## Try a build without releasing

On the Actions tab, open **Build and release**, press **Run workflow**, and when it finishes download the **game-builds** zip from the run's page (kept for 14 days). A pull request that changes the workflow, the shared Godot setup or `export_presets.cfg` runs the same build as a check.

## Android signing

These APKs are **debug-signed**: fine for installing on your own phone, not for the Play Store (a signed release build is item 9 on the roadmap list).

Android installs an update over an installed app only when both are signed with the same key. Unless you give the workflow a key, each build makes a one-off key for itself, so a new APK will not install over an older one: **uninstall the old one first**. That takes the game's own saves with it, so the game keeps copies: each time it is left, every house is written to `Documents/Generations` (`ui/play/save_copies.gd`; an iron-man house has none), and **Import from file** on the title's save slots brings one back after the new install. (Not yet tried on a phone.) The preset's `retain_data_on_uninstall` stays off on purpose: kept data belongs to the old key, and an APK signed with another would then not install at all. To keep one key for every build, store a keystore in the repository secrets once:

```bash
keytool -genkeypair -keystore game.keystore -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 game.keystore
```

Use the same password for the keystore and the key. Then, under **Settings > Secrets and variables > Actions**, add:

- `ANDROID_KEYSTORE_BASE64`: the output of the `base64` command
- `ANDROID_KEYSTORE_PASSWORD`: the password
- `ANDROID_KEY_ALIAS`: only if you used a different alias than `androiddebugkey`

Keep the `game.keystore` file somewhere safe. If it is lost, every phone has to uninstall and reinstall once. APKs already installed from other builds were signed with other keys, so they need that one uninstall too.

## Windows

The exe is not code-signed, so Windows SmartScreen may say "Windows protected your PC" the first time: choose **More info > Run anyway**.

## Linux

Unpack the tar and run the program inside: `tar -xzf GenerationalLegacy-linux-x86_64.tar.gz && ./GenerationalLegacy.x86_64`. It is one file with the game's data inside it. The build starts it once with no window to check that it runs.

## macOS

Unzip and open **Generations.app**. The app is signed only "ad hoc" (no Apple developer account), not notarised, so macOS will refuse it the first time: right-click the app and choose **Open**, then **Open** again, or allow it under **System Settings > Privacy & Security**. If it says the app is damaged, the download was quarantined: run `xattr -dr com.apple.quarantine "Generations.app"` in Terminal once. The Mac app is built and its contents checked on GitHub, but **nobody has run it on a Mac yet**; a signed, notarised build needs an Apple developer account.

## Changing the Godot version

The version and its checksums are set in one place, `.github/actions/setup-godot/action.yml`, which both the test and release workflows use. That file also lists which export templates are unpacked; a new platform needs its template added there. The checksums are in the `SHA512-SUMS.txt` file on the release at https://github.com/godotengine/godot-builds/releases (one for the editor zip, one for the export templates).
