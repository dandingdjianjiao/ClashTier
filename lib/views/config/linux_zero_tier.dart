import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/zero_tier/native_linux.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

class LinuxZeroTierView extends StatefulWidget {
  const LinuxZeroTierView({super.key});

  @override
  State<LinuxZeroTierView> createState() => _LinuxZeroTierViewState();
}

class _LinuxZeroTierViewState extends State<LinuxZeroTierView>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<LinuxZeroTierView>,
        RouteMotionHoldMixin<LinuxZeroTierView> {
  LinuxZeroTierNetwork? _network;
  var _loaded = false;

  @override
  Duration get pollInterval => const Duration(seconds: 5);

  @override
  Future<void> poll(PollGuard isCurrent) async {
    final network = await readLinuxZeroTierNetwork();
    if (!isCurrent()) return;
    showFirstContent(() {
      if (!isCurrent()) return;
      setState(() {
        _network = network;
        _loaded = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final addresses = _network?.addresses ?? const [];
    final subnets = _network?.subnets ?? const [];
    return Scaffold(
      title: l.zeroTier,
      body: NullStatusSwitcher(
        isLoading: !_loaded,
        child: ListView(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          children: [
            generateSection(
              items: [
                ListItem(
                  title: Text(l.status),
                  subtitle: Text(
                    addresses.isEmpty ? l.disconnected : l.connected,
                  ),
                ),
                if (addresses.isNotEmpty)
                  ListItem(
                    title: Text(l.zeroTierVirtualAddresses),
                    subtitle: Text(addresses.join('\n')),
                  ),
                if (subnets.isNotEmpty)
                  ListItem(
                    title: Text(l.zeroTierManagedSubnets),
                    subtitle: Text(subnets.join('\n')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
