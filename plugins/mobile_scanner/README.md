# Mobile Scanner in ClashTier

This package is adapted from
[mobile_scanner 7.4.2](https://pub.dev/packages/mobile_scanner/versions/7.4.2).
The original BSD-3-Clause license and copyright notice are in [LICENSE](LICENSE).
The upstream package archive SHA-256 is
`5a51ea79f0cf8293f616a5d08baae185b59b5e6bb24df01f2a63037ade0bade0`.

ClashTier modified the Android decoder on 2026-12-01. CameraX supplies
the preview and camera controls. ZXing 3.5.4 decodes camera frames and
imported images locally. The Android implementation supports manual zoom.
The Dart API is retained. The scanner widgets use Flutter's base widgets.
The Apple and web implementations come from the upstream package.
