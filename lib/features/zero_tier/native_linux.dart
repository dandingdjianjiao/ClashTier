import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/features/zero_tier/profile.dart';

class LinuxZeroTierNetwork {
  static final _deviceName = RegExp(r'^zt[0-9a-z]+$');

  final List<String> addresses;
  final List<String> subnets;
  final int? serviceUid;

  const LinuxZeroTierNetwork({
    required this.addresses,
    required this.subnets,
    this.serviceUid,
  });

  static LinuxZeroTierNetwork? fromKernel(
    List<Map<String, Object?>> links,
    List<Map<String, Object?>> routes, {
    int? serviceUid,
  }) {
    final interfaces = {
      for (final link in links)
        if (link case {
          'ifname': final String name,
          'flags': final List flags,
          'linkinfo': {'info_kind': 'tun', 'info_data': {'type': 'tap'}},
        } when _deviceName.hasMatch(name) && flags.contains('UP'))
          name: _records(link['addr_info']),
    };
    if (interfaces.isEmpty) return null;

    final addresses = <String>{};
    final subnets = <String>[];
    for (final address in interfaces.values.expand((entries) => entries)) {
      if (address case {
        'scope': 'global',
        'local': final String local,
        'prefixlen': final int prefix,
      }) {
        addresses.add(local);
        subnets.add('$local/$prefix');
      }
    }
    for (final route in routes) {
      if (route case {
        'dev': final String device,
        'dst': final String target,
      } when interfaces.containsKey(device) && target != 'default') {
        subnets.add(
          target.contains('/')
              ? target
              : '$target/${target.contains(':') ? 128 : 32}',
        );
      }
    }
    return LinuxZeroTierNetwork(
      addresses: addresses.toList()..sort(),
      subnets: normalizeZeroTierSubnets(subnets),
      serviceUid: serviceUid != null && serviceUid > 0 ? serviceUid : null,
    );
  }
}

List<Map<String, Object?>> _records(Object? value) =>
    value is List ? value.whereType<Map<String, Object?>>().toList() : [];

Future<List<Map<String, Object?>>> _readIp(List<String> arguments) async {
  final result = await Process.run('ip', ['-json', ...arguments]);
  return result.exitCode == 0
      ? _records(jsonDecode(result.stdout as String))
      : [];
}

Future<int?> _serviceUid() async {
  try {
    final result = await Process.run('systemctl', [
      'show',
      '--value',
      '--property=MainPID',
      'zerotier-one.service',
    ]);
    final pid = int.tryParse((result.stdout as String).trim());
    if (result.exitCode != 0 || pid == null || pid < 1) return null;
    final status = await File('/proc/$pid/status').readAsString();
    if (!RegExp(r'^Name:\s+zerotier-one$', multiLine: true).hasMatch(status)) {
      return null;
    }
    final uid = RegExp(
      r'^Uid:\s+\d+\s+(\d+)',
      multiLine: true,
    ).firstMatch(status)?.group(1);
    return uid == null ? null : int.tryParse(uid);
  } on ProcessException {
    return null;
  } on FileSystemException {
    return null;
  }
}

Future<LinuxZeroTierNetwork?> readLinuxZeroTierNetwork() async {
  if (!Platform.isLinux) return null;
  try {
    final links = await _readIp(['-details', 'address', 'show', 'type', 'tun']);
    if (!links.any(
      (link) => (link['ifname'] as String?)?.startsWith('zt') ?? false,
    )) {
      return null;
    }
    final routes = await Future.wait([
      for (final family in ['-4', '-6'])
        _readIp([family, 'route', 'show', 'table', 'main']),
    ]);
    return LinuxZeroTierNetwork.fromKernel(
      links,
      routes.expand((entries) => entries).toList(),
      serviceUid: await _serviceUid(),
    );
  } on ProcessException {
    return null;
  } on FormatException {
    return null;
  }
}
