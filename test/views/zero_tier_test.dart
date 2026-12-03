import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/zero_tier_status.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/config/zero_tier.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

const _networkId = 'ab0123456789cdef';

Finder _field(String title) => find.descendant(
  of: find.widgetWithText(FormRow, title),
  matching: find.byType(TextFormField),
);

void main() {
  testWidgets(
    'form errors keep settings and a saved network shows its status',
    (tester) async {
      final core = _MockCore();
      var reject = true;
      when(() => core.validateZeroTier(_networkId, null)).thenAnswer((_) async {
        if (reject) {
          throw const CoreMethodException(
            code: 'invalid_zerotier_network',
            message: 'invalid ZeroTier network ID',
          );
        }
      });
      when(core.getZeroTierStatus).thenAnswer(
        (_) async => const ZeroTierStatus(
          networkId: _networkId,
          nodeId: 'aabbccddee',
          state: 'online',
          addresses: ['10.20.30.42'],
          subnets: ['10.20.30.0/24'],
          peers: [(nodeId: '1122334455', link: 'relayed')],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ZeroTierView()),
        ),
      );
      final l = currentAppLocalizations;
      await tester.tap(find.text(l.edit));
      await tester.pumpAndSettle();
      await tester.enterText(_field(l.zeroTierNetworkId), _networkId);
      await tester.enterText(_field(l.zeroTierSubnet), '10.20.30.0/24');
      await tester.tap(find.byTooltip(l.save));
      await tester.pumpAndSettle();
      expect(find.text(l.zeroTierInvalidNetworkId), findsOneWidget);
      expect(container.read(networkSettingProvider).zeroTier.enabled, isFalse);

      reject = false;
      await tester.tap(find.byTooltip(l.save));
      await tester.pumpAndSettle();
      expect(
        container.read(networkSettingProvider).zeroTier.networkId,
        _networkId,
      );
      expect(find.text('aabbccddee'), findsOneWidget);
      expect(find.text('10.20.30.42'), findsOneWidget);
      await tester.ensureVisible(find.text(l.zeroTierPeerRelay));
      expect(find.text(l.zeroTierPeerRelay), findsOneWidget);

      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(container.read(networkSettingProvider).zeroTier.enabled, isFalse);
      expect(find.text('aabbccddee'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'mobile proxies view integrates nodes and profiles segments and routes toProfiles',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      navigationPort = navigation;
      addTearDown(() => navigationPort = null);

      final profile = Profile.normal(label: 'Airport Sub').copyWith(
        currentGroupName: 'Selector',
        selectedMap: {'Selector': 'HK 01'},
      );
      const group = Group(
        name: 'Selector',
        type: GroupType.Selector,
        hidden: false,
        now: 'HK 01',
        all: [Proxy(name: 'HK 01', type: 'Shadowsocks')],
      );
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          currentGroupsStateProvider.overrideWithValue(
            const GroupsState(value: [group]),
          ),
          groupsProvider.overrideWithValue([group]),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(420, 900));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: ProxiesView()),
        ),
      );
      await tester.pumpAndSettle();

      final l = currentAppLocalizations;
      expect(find.byType(ConnectedButtonBar<ProxiesSegment>), findsOneWidget);
      expect(find.text(l.proxyNodes), findsOneWidget);
      expect(find.text(l.profiles), findsOneWidget);
      expect(find.byType(ProxiesListView), findsOneWidget);

      await tester.tap(find.text(l.profiles));
      await tester.pumpAndSettle();
      expect(find.byType(ProfilesContent), findsOneWidget);
      expect(find.text('Airport Sub'), findsOneWidget);

      await tester.tap(find.text(l.proxyNodes));
      await tester.pumpAndSettle();
      expect(find.byType(ProxiesListView), findsOneWidget);

      container.read(currentPageLabelProvider.notifier).toProfiles();
      await tester.pumpAndSettle();
      expect(container.read(shownPageLabelProvider), PageLabel.proxies);
      expect(find.text('Airport Sub'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
