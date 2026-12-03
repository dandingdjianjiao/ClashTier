# Building and publishing ClashTier 0.9.5

Use the source tree in `ClashTier-0.9.5-source.tar.zst` to build both release
artifacts. The archive contains the modified Mihomo and prism_ui source trees,
the scanner fork, build scripts, and dependency locks. `SOURCE-REVISION.txt`
records the upstream bases. A build can fetch unchanged dependencies from the
registries in the lockfiles. The matching ZeroTier Go module source is included
in `dependency-source/` under its original license.

## Build from the source archive

Use Flutter 3.50.1, Go 1.27, Rust 1.99 or a compatible toolchain, and `zstd`.
Building on Linux x86-64 also requires a C/C++ compiler, CMake, Ninja, `pkg-config`,
and the GTK 3 development libraries. The Linux app uses the existing ZeroTier
One service for the host's ZeroTier address and inbound connections.

```sh
tar --zstd -xf ClashTier-0.9.5-source.tar.zst
cd ClashTier-0.9.5
flutter pub get
flutter build linux --release
```

The Linux bundle is in `build/linux/x64/release/bundle/`. The release archive
names the bundled runner `ClashTier` and includes the project license, notices,
and the corresponding source archive's SHA-256.

To build the Arch package, place the portable Linux archive next to
`linux/packaging/arch/PKGBUILD` and run the following from that directory.

```sh
CLASHTIER_LINUX_SHA256="$(sha256sum ClashTier-0.9.5-linux-x86_64.tar.zst | cut -d ' ' -f 1)" \
  makepkg --nodeps
```

Install `clashtier-0.9.5-1-x86_64.pkg.tar.zst` with `pacman -U`. The package
adds the `clashtier` command and desktop launcher. Use the source archive and
the Linux archive from the same release when reproducing the package.

For Android, install JDK 21, the Android SDK platform 37, NDK `28.2.13676358`,
and the Android build tools. Export `JAVA_HOME` and `ANDROID_HOME` for the
installed toolchains. This builds an unsigned ARM64 APK.

```sh
ORG_GRADLE_PROJECT_unsignedPublication=true \
  flutter build apk --release --target-platform android-arm64 --split-per-abi
```

The APK is staged under `build/app/outputs/apk/release/`. Sign it before
distributing it. Future releases of `io.tierlink.app` must use a compatible
signing key to install as updates.

```sh
apksigner sign --ks /path/to/release.jks \
  --out ClashTier-0.9.5-android-arm64-v8a.apk /path/to/unsigned.apk
apksigner verify --verbose ClashTier-0.9.5-android-arm64-v8a.apk
```

## Release contents

- Use the source archive from this build for the GitHub repository and attach
  it to the same GitHub release as the corresponding Linux bundles and any
  signed Android APK. Keep the corresponding source available with each binary.
  The archives preserve the original notices and GPL-3.0 terms. [GPLv3 §6](https://www.gnu.org/licenses/gpl-3.0.html#section6)
- Attach `SHA256SUMS` for the published files. Calculate the entry for the
  signed Android APK after signing it.
- Android QR scanning uses ZXing. Mobile Scanner's Android integration supports
  manual zoom and scan results used for subscription imports.
- Mihomo downloads geographic rule data on demand when needed by an imported
  profile. A newly installed app needs network access for that initial download.
- OpenVPN supports uncompressed profiles. A `comp-lzo yes` or `comp-lzo adaptive`
  profile requires server-side compression to be turned off before it can be used.
- The shipped core uses `no_easytier`. EasyTier's prebuilt WebAssembly artifact
  names source commit `5f1eaa7c9f9d3e89e9b75a6d87531a436fae40c4`, which was
  unavailable from upstream when this release was prepared.
- The in-app updater uses FlClash's upstream release feed. The ClashTier release
  files in this pack use manual installation.

Review [the third-party notices](THIRD_PARTY_NOTICES.md) when updating an
asset or dependency. Run `python3 tool/release_notices.py` with the Go and
Rust toolchains available to refresh the native notices. Use
`./gradlew :app:dependencies --configuration releaseRuntimeClasspath` in
`android/` to verify Android dependency changes against the Android notices.
