# ClashTier third-party notices

ClashTier is based on FlClash 0.9.5 (commit
[`deba70d`](https://github.com/concord-net/FlClash/tree/deba70d80d2af509171f9c6465de9d14719f0399)).
The changes in the 2026-12-01 source release include the ClashTier build and
interface, Android ZeroTier integration, Linux system ZeroTier integration,
and changes to the scanner and distribution assets. The original authors'
copyright and license notices continue to apply.

- FlClash, the modified Mihomo fork, and prism_ui use GPL-3.0. Their license
  texts and existing file notices are retained at [LICENSE](LICENSE),
  [core/Clash.Meta/LICENSE](core/Clash.Meta/LICENSE), and
  [plugins/prism_ui/LICENSE](plugins/prism_ui/LICENSE). The prism_ui
  [NOTICE](plugins/prism_ui/NOTICE) credits its adapted components.
- The [Mobile Scanner fork](plugins/mobile_scanner/README.md) retains the
  BSD-3-Clause license. Android uses
  [ZXing 3.5.4](https://github.com/zxing/zxing/tree/zxing-3.5.4) under
  Apache-2.0 along with CameraX. The [Android dependency notices](assets/licenses/ANDROID_NOTICES.txt)
  cover the packaged Java and Android dependencies. Flutter's package notices
  are included in `flutter_assets/NOTICES.Z`.
- The Go cores use
  [zerotier-go at 13fa6f45da5f](https://github.com/MetaCubeX/zerotier-go/tree/13fa6f45da5f)
  under MPL-2.0. Its NOTICE credits the ZeroTierOne engine to ZeroTier, Inc.
  Linux also uses the locally installed ZeroTier One system service.
- JetBrains Mono 2.304 is copyright © 2020 the JetBrains Mono Project Authors
  and ships under the [SIL Open Font License 1.1](assets/fonts/JetBrainsMono-OFL.txt).
  Twemoji Mozilla comes from [twemoji-colr v0.7.0](https://github.com/mozilla/twemoji-colr/releases/tag/v0.7.0).
  The [font notices](assets/fonts/Twemoji-LICENSE.md) cover Mozilla's Apache-2.0
  code and the Twemoji artwork under CC BY 4.0.
- The [service icon notice](assets/images/services/LICENSE.md) records the
  Simple Icons attribution and the locally drawn icons.
- The CA bundle is the [2026-09-25 curl CA extract](https://curl.se/ca/cacert-2026-09-25.pem),
  derived from Mozilla's certificate store. The SHA-256 is
  `a41b5d356aea97a529fe27e0f7316d2f9d946d75927476cf9cf1b90637d00505`.

The [native notices](assets/licenses/NATIVE_NOTICES.txt) record the pinned
Go and Rust dependencies. Each binary release links to its corresponding
source archive, which includes the modified core, build instructions and
dependency lockfiles.
