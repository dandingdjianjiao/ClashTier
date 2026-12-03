import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/cidr.dart';
import 'package:fl_clash/models/config.dart';
import 'package:fl_clash/models/zero_tier_status.dart';
import 'package:path/path.dart';

const zeroTierPlanetMaxBytes = 64 * 1024;
const _stateDirectory = 'clashtier-zerotier';

final _networkId = RegExp(r'^[0-9a-fA-F]{16}$');

bool isZeroTierNetworkId(String input) =>
    _networkId.hasMatch(input) && input != '0000000000000000';

bool isZeroTierSubnet(String input) => isCidr(input) && !input.endsWith('/0');

List<String> normalizeZeroTierSubnets(Iterable<String> subnets) => {
  for (final subnet in subnets.where(isZeroTierSubnet))
    subtractCidrs([subnet], const []).single,
}.toList()..sort();

List<String> configuredZeroTierSubnets(ZeroTierSettings settings) {
  if (!settings.enabled ||
      !isZeroTierNetworkId(settings.networkId) ||
      !isZeroTierSubnet(settings.subnet)) {
    return const [];
  }
  return normalizeZeroTierSubnets([
    settings.subnet,
    ...settings.managedSubnets,
  ]);
}

List<String>? learnedZeroTierSubnets(
  ZeroTierSettings settings,
  ZeroTierStatus? status,
) {
  if (!settings.enabled ||
      status == null ||
      status.networkId != settings.networkId ||
      status.addresses.isEmpty) {
    return null;
  }
  return normalizeZeroTierSubnets(status.subnets);
}

Future<ZeroTierProfile?> prepareZeroTierProfile(
  ZeroTierSettings settings, {
  required Future<String> Function() homeDirectory,
}) async {
  final subnets = configuredZeroTierSubnets(settings);
  if (subnets.isEmpty) return null;
  final planet = settings.planet;
  final planetPath = planet == null
      ? null
      : await _storePlanet(planet, await homeDirectory());
  return (settings: settings, subnets: subnets, planetPath: planetPath);
}

Future<String> _storePlanet(String planet, String directory) async {
  final bytes = base64Decode(planet);
  final relativePath = join(_stateDirectory, '${sha256.convert(bytes)}.planet');
  final file = File(join(directory, relativePath));
  if (!await file.exists()) {
    await file.parent.create(recursive: true);
    final staging = await file.parent.createTemp('.planet-');
    try {
      final staged = File(join(staging.path, 'planet'));
      await staged.writeAsBytes(bytes, flush: true);
      await staged.rename(file.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }
  return relativePath;
}

void injectZeroTier(
  Map<dynamic, dynamic> config,
  ZeroTierProfile profile, {
  required Set<String> outbounds,
}) {
  final (:settings, :subnets, :planetPath) = profile;
  const baseName = 'ClashTier ZeroTier';
  var name = baseName;
  for (var suffix = 2; outbounds.contains(name); suffix++) {
    name = '$baseName $suffix';
  }
  final dialer = settings.dialerProxy;
  config['proxies'] = [
    if (config['proxies'] case final List<dynamic> proxies) ...proxies,
    {
      'name': name,
      'type': 'zerotier',
      'network': settings.networkId.toLowerCase(),
      'state-dir': _stateDirectory,
      'udp': true,
      'x-clashtier-managed': true,
      if (planetPath != null) ...{
        'planet': planetPath,
        'tcp-fallback-mode': 'disable',
      },
      if (dialer.isNotEmpty && dialer != 'DIRECT')
        'dialer-proxy': outbounds.contains(dialer) ? dialer : 'REJECT',
    },
  ];
  config['rules'] = [
    for (final subnet in subnets)
      '${subnet.contains(':') ? 'IP-CIDR6' : 'IP-CIDR'},$subnet,$name,no-resolve',
    if (config['rules'] case final List<dynamic> rules) ...rules,
  ];
}
