# Installing test releases

## Alpha 5 requires a clean installation

`1.0.0-alpha.5+6` establishes the corrected **getBible** product and package
names. Remove any earlier alpha installation and its local test data first;
for a Web installation, clear that deployment's site data. This is an intentional
development reset. Old installation directories, database names and package
names have no aliases, automatic migration or upgrade bridge in this release.
Earlier published assets remain immutable historical builds. Fresh packages use
the naming and commands below; do not apply them to older downloads.

## Downloads

Download from [getbible/app Releases](https://github.com/getbible/app/releases).
Alpha, beta and release-candidate builds have the **Pre-release** label. Their
notes contain direct links to the actual installers, source commit and successful
CI run. Use the same release version across devices when reporting a problem.
The auto-generated **Source code** ZIP/tarball contains source code, not an app.

For an unmerged PR, open its successful **Flutter CI** run and download a
`packages-<platform>-<version>` artifact. Sign into GitHub to download Actions
artifacts and extract that outer ZIP first. The installers inside are already
versioned; no Flutter SDK or compilation is needed to install them.

## Choose the package

| Device | Download | Installation |
|---|---|---|
| Debian/Ubuntu x64 | `linux-x64.deb` | Open with a package manager or use `sudo apt install ./<downloaded-file>.deb`. |
| Fedora 44 x86_64 | `linux-x64.rpm` | Enable the getBible feed and install `getbible` with DNF. |
| Arch Linux x86_64 | `linux-x64.pkg.tar.zst` | Enable the getBible feed and install `getbible` with Pacman. |
| Other compatible Linux x64 | `linux-x64.tar.gz` | Extract the entire folder and run `getbible` inside it; install its GTK/runtime dependencies from the host distribution. |
| Windows x64 | `windows-x64-setup.exe` | Run the installer; it installs for the current user without administrator access. |
| macOS | `macos-<architecture>.dmg` | Open, drag getBible into Applications, then launch it. `universal` supports both Intel and Apple Silicon. |
| Android phone/tablet or emulator | `android-multiarch-debug.apk` | Install the APK, allowing installation from the chosen source, or use `adb install -r <downloaded-file>.apk`. |
| iPhone/iPad Simulator on macOS | `ios-simulator-<architecture>.app.zip` | Extract with `ditto`, install with `xcrun simctl`, then launch in Xcode Simulator. |
| Chrome or another supported browser | `web-browser.zip` | Extract and serve over HTTP on localhost or HTTPS on a server, at its recorded base path. |

Filenames also include `getbible-<version>-build.<number>-`. The complete
commands in each release's notes use that release's actual filenames. Optional
`-signed` desktop installers and signed Android release APKs should be preferred
when provided. A portable Windows ZIP or macOS APP ZIP is also available; extract
the complete bundle so runtime libraries, assets and executable permissions are
preserved.

## VDM Linux feeds

**getBible** is the native Flutter reader. Its Linux package and launcher are
`getbible`. The [separate desktop wrapper](https://github.com/getbible/desktop) opens the website in a WebView.

| Target (x86_64) | Alpha, beta and RC feed | Stable feed | Install after registering the feed |
|---|---|---|---|
| Ubuntu 22.04, 24.04, 26.04 | `jammy-preview`, `noble-preview`, `resolute-preview` | `jammy`, `noble`, `resolute` | `sudo apt install getbible` |
| Debian 13 | `trixie-preview` | `trixie` | `sudo apt install getbible` |
| Fedora 44 | `fedora44-preview` | `fedora44` | `sudo dnf install getbible` |
| Arch Linux | `preview` | `stable` | `sudo pacman -Syu getbible` |

The [getBible package installation page](https://get.vastdevelopmentmethod.com/assets/install.html?owner=getBible)
lists the available repository configurations. Choose the preview feed for
alpha releases. Stable feeds receive the first stable release. Run `getbible`
or open **getBible** from the desktop menu. Regular system updates use the
same channel. The portable Linux archive is available through GitHub Releases
and VDM Generic packages.

To enable the current preview on a supported Ubuntu or Debian system, run:

```bash
(
  set -eu
  . /etc/os-release
  case "$VERSION_CODENAME" in jammy|noble|resolute|trixie) ;; *) exit 1 ;; esac
  test "$(dpkg --print-architecture)" = amd64
  key="$(mktemp)"
  trap 'rm -f "$key"' EXIT
  feed='https://get.vastdevelopmentmethod.com/api/packages/getBible/debian'
  curl -fsSL "$feed/repository.key" -o "$key"
  fingerprint="$(gpg --batch --show-keys --with-colons "$key" |
    awk -F: '$1=="pub"{p=1} $1=="fpr" && p{print $10;p=0}')"
  test "$fingerprint" = 588F09B0F298AB9F4C95524905DB97D4B93E1C04
  sudo install -D -m 0644 "$key" /etc/apt/keyrings/getbible.asc
  sudo tee /etc/apt/sources.list.d/getbible-preview.sources >/dev/null <<EOF
Types: deb
URIs: $feed
Suites: ${VERSION_CODENAME}-preview
Components: main
Architectures: amd64
Signed-By: /etc/apt/keyrings/getbible.asc
EOF
  sudo apt update
  apt-cache policy getbible
  sudo apt install getbible
)
```

To upgrade, run `sudo apt update && sudo apt install --only-upgrade getbible`.
To remove the system package, run `sudo apt remove getbible`.

### Fedora 44

Register the preview repository and verify its signing key before installing.

```bash
(
  set -eu
  feed='https://get.vastdevelopmentmethod.com/api/packages/getBible/rpm'
  key="$(mktemp)"
  trap 'rm -f "$key"' EXIT
  curl -fsSL "$feed/repository.key" -o "$key"
  fingerprint="$(gpg --batch --show-keys --with-colons "$key" |
    awk -F: '$1=="pub"{p=1} $1=="fpr" && p{print $10;p=0}')"
  test "$fingerprint" = 28276024A37DD28C8BA69279913166FA191AC110
  sudo install -D -m 0644 "$key" /etc/pki/rpm-gpg/getbible-vdm.key
  sudo tee /etc/yum.repos.d/getbible-preview.repo >/dev/null <<EOF
[getbible-preview]
name=getBible preview
baseurl=$feed/fedora44-preview
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/getbible-vdm.key
EOF
  sudo dnf --refresh install --from-repo=getbible-preview getbible
)
```

### Arch Linux

Import the preview signing key and verify its fingerprint before granting it
local trust.

```bash
(
  set -eu
  key="$(mktemp)"
  trap 'rm -f "$key"' EXIT
  curl -fsSL 'https://get.vastdevelopmentmethod.com/api/packages/getBible/arch/repository.key' -o "$key"
  fingerprint="$(gpg --batch --show-keys --with-colons "$key" |
    awk -F: '$1=="pub"{p=1} $1=="fpr" && p{print $10;p=0}')"
  test "$fingerprint" = 0ACCB2CC81589105B9BB412293DAECCDA3325351
  sudo pacman-key --add "$key"
  sudo pacman-key --lsign-key "$fingerprint"
)
```

Add this repository to `/etc/pacman.conf` and install with
`sudo pacman -Syu getbible-preview/getbible`.

```ini
[getbible-preview]
SigLevel = Required
Server = https://get.vastdevelopmentmethod.com/api/packages/getBible/arch/preview/$arch
```

## Verify and open unsigned desktop builds

Each platform includes `-SHA256SUMS` and `-manifest.json`. The manifest identifies
the source commit, version, architecture, signing state and SHA-256 of every
package. On Linux, use `sha256sum <downloaded-file>`; on macOS,
`shasum -a 256 <downloaded-file>`; on Windows PowerShell,
`Get-FileHash -Algorithm SHA256 <downloaded-file>`. Compare the result with its
entry in SHA256SUMS. If every file listed in a platform's checksum file is in the
same folder, `sha256sum -c <platform-SHA256SUMS>` verifies the full set on Linux.

Windows SmartScreen may warn because a test EXE has no distribution signature.
After verifying the download's source and checksum, choose **More info → Run
anyway** if your device policy permits. The installer bundles the Microsoft C++
runtime and does not download a prerequisite at install time.

For an unsigned macOS download, first attempt to open the app, then use
**System Settings → Privacy & Security → Open Anyway** if Gatekeeper blocks it
and your device policy allows this override. This accepts that specific app;
there is no need to disable Gatekeeper globally. Apple documents the process in
[Open apps safely on your Mac](https://support.apple.com/102445). A damaged bundle
or wrong CPU architecture is a separate problem; accepting a warning will not
repair it. Download and extract the original archive again before reporting it.

## Mobile test limits

The debug APK is installable on physical Android phones/tablets and compatible
emulators. An unsigned release APK is build-validation output and needs signing;
an AAB is intended for Play Console upload, not direct installation. Separate CI
runs can use different debug keys. If Android reports an incompatible signature
during an update, export a complete private backup from the existing installation
before deciding to uninstall it. Uninstalling Android applications deletes their
private data. Configuring a persistent release key avoids this identity change.

On macOS with Xcode, start the desired simulator and extract the simulator ZIP
using the exact command and filename in that release's notes. The equivalent
installation sequence after extraction into `ios-simulator/` is:

```bash
xcrun simctl install booted ios-simulator/Runner.app
xcrun simctl launch booted life.getbible.mobile
```

Match the package's CPU architecture to the simulator. The `ios-device` unsigned
APP ZIP **cannot be installed on a physical iPhone or iPad** by accepting a
warning. Apple requires provisioning/signing for devices. The optional signed
App Store IPA still needs an authorized TestFlight/App Store Connect upload; it
is not an ad-hoc sideload package. Store upload is a later workflow and is not
performed by these builds.

## Web test hosting

The default bundle base path is `/flutter/`. Extract the Web ZIP into
`preview/flutter/`, serve its parent with
`python3 -m http.server 8000 --directory preview`, and open
`http://localhost:8000/flutter/`. A custom manual CI build records its actual
`base_href` in the manifest and release notes; use that path instead. Keep the
database/offline worker and Wasm files beside the other app assets. Opening
`index.html` through `file://` is unsupported. Browser-private data belongs to
the origin, so changing the hostname or port gives a different local data store.

The reader uses friendly paths such as `/flutter/kjv/Genesis/1/3`. A production
host must rewrite otherwise-unmatched HTML navigation requests under the base
path to that deployment's `index.html`, while returning real missing-asset
errors for JavaScript, Wasm and other files. This is required for a first visit
directly to a passage before a service worker controls the browser. Python's
simple file server has no SPA fallback: begin the local test at `/flutter/` and
wait for shell preparation before testing passage reloads.

After the initial online visit finishes preparing application files, this shell
can reopen from the same origin with the network unavailable. Let automatic
selected-Bible and dictionary/commentary downloads finish for complete offline
content; check their status and exclusions in **Downloads & storage**. The full
bookmarks corpus remains an optional manual download. Browser
storage eviction or explicitly clearing site data can remove the app shell or
private data; export private backups. Application updates prepare a new verified
cache while existing tabs retain their current app version. Close all tabs for
that deployment and reopen it to activate a waiting update; the app does not
force-reload an open private editor.

## Updates, links and removal

Export **Backup and restore → Complete private backup** before testing a new
version. Follow the clean-install requirement above when moving from an earlier
alpha. The application identifier is `life.getbible.mobile`; subsequent ordinary
desktop updates preserve current-identity private data. Replacing Linux files through DEB,
running the Windows installer again, or replacing the macOS APP updates the app
without intentionally deleting its database. A backup remains necessary before
downgrades or operating-system/device cleanup.

The Linux DEB and Windows installer register the `getbible:` passage scheme.
For example, `getbible:///KJV/John/3?verse=16` opens John 3:16 in the installed
app. Portable extraction does not register an operating-system protocol handler.
The app validates links and protects an active private editor before navigation.
Public HTTPS association depends on the website's domain-association
configuration and platform signing; a desktop installer does not take over all
web links.

Remove Linux DEB installs with `sudo apt remove getbible`, Windows installs
through **Installed apps**, and macOS installs by removing getBible from
Applications. The desktop installers do not deliberately erase private user
files during removal. OS cleanup tools and mobile uninstallation can remove
private data, so keep exported backups outside the app's own data directory.

When reporting a problem, include the release version, operating system/CPU,
package filename, source CI run, installation method and exact error. Do not
attach private backups or signing credentials to a public issue.
