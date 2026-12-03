import 'dart:convert';
import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/features/zero_tier/profile.dart';
import 'package:fl_clash/models/config.dart';
import 'package:fl_clash/models/zero_tier_status.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ZeroTierView extends ConsumerWidget {
  const ZeroTierView({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    ZeroTierSettings settings,
  ) async {
    final result = await showFormSheet<ZeroTierSettings>(
      context: context,
      builder: (_) => _ZeroTierForm(settings: settings),
    );
    if (result == null || !context.mounted) return;
    ref.read(networkSettingProvider.notifier).update((state) {
      final previous = state.zeroTier;
      return state.copyWith(
        zeroTier: result.copyWith(
          managedSubnets:
              result.networkId == previous.networkId &&
                  result.planet == previous.planet
              ? previous.managedSubnets
              : const [],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final settings = ref.watch(
      networkSettingProvider.select((state) => state.zeroTier),
    );
    final ruleMode = ref.watch(
      patchClashConfigProvider.select((state) => state.mode == Mode.rule),
    );
    final ipv6 = ref.watch(vpnSettingProvider.select((state) => state.ipv6));
    final unconfigured = settings.networkId.isEmpty;
    return Scaffold(
      title: l.zeroTier,
      iconActions: [
        if (!unconfigured)
          IconButtonData(
            glyph: AppGlyphs.edit,
            tooltip: l.edit,
            onPressed: () => _edit(context, ref, settings),
          ),
      ],
      body: NullStatusSwitcher(
        isEmpty: unconfigured,
        nullStatus: NullStatus(
          label: l.zeroTier,
          description: l.zeroTierEmptyDesc,
          illustration: NullStatusIllustration.zeroTier,
          action: TonalButton(
            size: TonalButtonSize.bar,
            glyph: AppGlyphs.edit,
            label: l.edit,
            onPressed: () => _edit(context, ref, settings),
          ),
        ),
        child: ListView(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          children: [
            generateSection(
              items: [
                ConfigToggleItem(
                  title: (l) => l.zeroTier,
                  selector: networkSettingProvider.select(
                    (state) => state.zeroTier.enabled,
                  ),
                  onChanged: (ref, enabled) => ref
                      .read(networkSettingProvider.notifier)
                      .update(
                        (state) => state.copyWith.zeroTier(enabled: enabled),
                      ),
                ),
                ListItem(
                  title: Text(l.zeroTierNetworkId),
                  subtitle: Text(settings.networkId),
                  trailing: Text(l.edit),
                  onTap: () => _edit(context, ref, settings),
                ),
                if (settings.subnet.isNotEmpty)
                  ListItem(
                    title: Text(l.zeroTierSubnet),
                    subtitle: Text(settings.subnet),
                    onTap: () => _edit(context, ref, settings),
                  ),
                ListItem(
                  title: Text(l.zeroTierPlanet),
                  subtitle: Text(
                    settings.planet == null
                        ? l.defaultText
                        : l.zeroTierCustomPlanet,
                  ),
                  onTap: () => _edit(context, ref, settings),
                ),
                if (settings.dialerProxy.isNotEmpty)
                  ListItem(
                    title: Text(l.zeroTierDialerProxy),
                    subtitle: Text(settings.dialerProxy),
                    onTap: () => _edit(context, ref, settings),
                  ),
              ],
              footer: settings.enabled && !ruleMode
                  ? l.zeroTierRuleModeRequired
                  : settings.enabled && !ipv6 && settings.subnet.contains(':')
                  ? l.zeroTierIpv6Required
                  : null,
            ),
            if (settings.enabled)
              _ZeroTierStatusSection(
                key: ValueKey(settings.networkId),
                networkId: settings.networkId,
              ),
          ],
        ),
      ),
    );
  }
}

class _ZeroTierStatusSection extends ConsumerStatefulWidget {
  const _ZeroTierStatusSection({super.key, required this.networkId});

  final String networkId;

  @override
  ConsumerState<_ZeroTierStatusSection> createState() =>
      _ZeroTierStatusSectionState();
}

class _ZeroTierStatusSectionState extends ConsumerState<_ZeroTierStatusSection>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<_ZeroTierStatusSection>,
        RouteMotionHoldMixin<_ZeroTierStatusSection> {
  ZeroTierStatus? _status;
  bool _failed = false;

  @override
  Duration get pollInterval => const Duration(seconds: 3);

  @override
  Future<void> poll(PollGuard isCurrent) async {
    try {
      final status = await ref.read(coreHandlerProvider).getZeroTierStatus();
      if (!isCurrent()) return;
      showFirstContent(() {
        if (!isCurrent()) return;
        setState(() {
          _status = status?.networkId == widget.networkId ? status : null;
          _failed = false;
        });
      });
    } catch (_) {
      if (!isCurrent()) return;
      updateWhenRouteSettled(() {
        if (!isCurrent()) return;
        setState(() {
          _status = null;
          _failed = true;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final status = _status;
    final label = switch (status?.state) {
      'online' => l.connected,
      'offline' => l.disconnected,
      'connecting' => l.zeroTierConnecting,
      'access-denied' => l.zeroTierAccessDenied,
      'not-found' => l.zeroTierNetworkNotFound,
      'authentication-required' => l.zeroTierAuthenticationRequired,
      'dialer-unavailable' => l.zeroTierDialerUnavailable,
      'error' => l.error,
      _ => _failed ? l.noData : l.zeroTierWaitingForVpn,
    };
    final nodeId = status?.nodeId ?? '';
    final addresses = status?.addresses ?? const <String>[];
    final subnets = status?.subnets ?? const <String>[];
    final peers = status?.peers ?? const <ZeroTierPeer>[];
    return Column(
      children: [
        generateSection(
          items: [
            ListItem(title: Text(l.status), subtitle: Text(label)),
            if (nodeId.isNotEmpty)
              ListItem(
                title: Text(l.zeroTierNodeId),
                subtitle: Text(nodeId),
                trailing: Text(l.copy),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: nodeId));
                  if (context.mounted) {
                    dialogs.showBanner(
                      l.copySuccess,
                      level: BannerLevel.success,
                    );
                  }
                },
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
          footer: status?.error,
        ),
        if (peers.isNotEmpty)
          generateSection(
            title: l.zeroTierPeers,
            items: [
              for (final peer in peers)
                ListItem(
                  title: Text(peer.nodeId),
                  trailing: Text(switch (peer.link) {
                    'direct' => l.zeroTierPeerDirect,
                    'relayed' => l.zeroTierPeerRelay,
                    _ => l.unknown,
                  }),
                ),
            ],
          ),
      ],
    );
  }
}

class _ZeroTierForm extends ConsumerStatefulWidget {
  const _ZeroTierForm({required this.settings});

  final ZeroTierSettings settings;

  @override
  ConsumerState<_ZeroTierForm> createState() => _ZeroTierFormState();
}

class _ZeroTierFormState extends ConsumerState<_ZeroTierForm> {
  late final _networkId = TextEditingController(
    text: widget.settings.networkId,
  );
  late final _subnet = TextEditingController(text: widget.settings.subnet);
  late final _dialer = TextEditingController(text: widget.settings.dialerProxy);
  late String? _planet = widget.settings.planet;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _networkId.dispose();
    _subnet.dispose();
    _dialer.dispose();
    super.dispose();
  }

  Future<void> _importPlanet() async {
    if (_busy) return;
    final l = context.appLocalizations;
    setState(() => _busy = true);
    try {
      final picked = await picker.pickerFile();
      if (picked == null || !mounted) return;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in picked.readAsByteStream()) {
        if (bytes.length + chunk.length > zeroTierPlanetMaxBytes) {
          throw const FormatException('planet too large');
        }
        bytes.add(chunk);
      }
      if (bytes.isEmpty) throw const FormatException('empty planet');
      if (!mounted) return;
      setState(() {
        _planet = base64Encode(bytes.takeBytes());
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = l.zeroTierInvalidPlanet);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.appLocalizations;
    final networkId = _networkId.text.trim().toLowerCase();
    final subnet = _subnet.text.trim();
    if (!isZeroTierNetworkId(networkId)) {
      setState(() => _error = l.zeroTierInvalidNetworkId);
      return;
    }
    if (!isZeroTierSubnet(subnet)) {
      setState(() => _error = l.zeroTierInvalidSubnet);
      return;
    }
    final result = widget.settings.copyWith(
      enabled: widget.settings.enabled || widget.settings.networkId.isEmpty,
      networkId: networkId,
      subnet: subnet,
      dialerProxy: _dialer.text.trim(),
      planet: _planet,
    );
    setState(() => _busy = true);
    try {
      await ref
          .read(coreHandlerProvider)
          .validateZeroTier(networkId, result.planet);
      if (mounted) Navigator.of(context).pop(result);
    } on CoreMethodException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.code) {
          'invalid_zerotier_network' => l.zeroTierInvalidNetworkId,
          'invalid_zerotier_planet' => l.zeroTierInvalidPlanet,
          _ => userFacingErrorMessage(error, l),
        };
      });
    } catch (error) {
      if (mounted) setState(() => _error = userFacingErrorMessage(error, l));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return FormPage(
      title: l.zeroTier,
      onSave: _save,
      saving: _busy,
      error: _error,
      children: [
        generateSection(
          items: [
            FormRow(
              title: l.zeroTierNetworkId,
              trailing: FormRowTextField(
                controller: _networkId,
                autocorrect: false,
                textInputAction: TextInputAction.next,
              ),
            ),
            FormRow(
              title: l.zeroTierSubnet,
              trailing: FormRowTextField(
                controller: _subnet,
                autocorrect: false,
                textInputAction: TextInputAction.next,
              ),
            ),
            FormRow(
              title: l.zeroTierDialerProxy,
              trailing: FormRowTextField(
                controller: _dialer,
                autocorrect: false,
                textInputAction: TextInputAction.done,
              ),
            ),
          ],
          footer: l.zeroTierDialerHint,
        ),
        generateSection(
          items: [
            ListItem(
              title: Text(l.zeroTierPlanet),
              subtitle: Text(
                _planet == null ? l.defaultText : l.zeroTierCustomPlanet,
              ),
              trailing: Text(l.import),
              onTap: _busy ? null : _importPlanet,
            ),
            if (_planet != null)
              ListItem(
                title: Text(l.zeroTierUseDefaultPlanet),
                onTap: _busy
                    ? null
                    : () => setState(() {
                        _planet = null;
                        _error = null;
                      }),
              ),
          ],
        ),
      ],
    );
  }
}
