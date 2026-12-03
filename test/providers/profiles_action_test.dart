import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_profiles.dart';

class _LocalProfilesAction extends ProfilesAction {
  @override
  Future<void> clearEffect(int profileId) async {}
}

class _RecordingSetupAction extends SetupAction {
  final requests = <bool>[];

  @override
  void build() {}

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    requests.add(running);
    return true;
  }
}

void main() {
  const profile = Profile(id: 1, autoUpdateDuration: Duration.zero);

  for (final zeroTierReady in [false, true]) {
    test(
      'deleting the last profile with ZeroTier ready = $zeroTierReady',
      () async {
        final setup = _RecordingSetupAction();
        final container = ProviderContainer.test(
          overrides: [
            profilesProvider.overrideWith(() => TestProfiles([profile])),
            profilesActionProvider.overrideWith(_LocalProfilesAction.new),
            setupActionProvider.overrideWith(() => setup),
            zeroTierVpnReadyProvider.overrideWithValue(zeroTierReady),
          ],
        );
        container.listen(currentProfileIdProvider, (_, _) {});
        container.read(currentProfileIdProvider.notifier).value = profile.id;

        await container
            .read(profilesActionProvider.notifier)
            .deleteProfile(profile.id);

        expect(container.read(profilesProvider), isEmpty);
        expect(container.read(currentProfileIdProvider), isNull);
        expect(setup.requests, zeroTierReady ? isEmpty : [false]);
      },
    );
  }
}
