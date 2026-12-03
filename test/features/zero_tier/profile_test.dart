import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/cidr.dart';
import 'package:fl_clash/common/task.dart';
import 'package:fl_clash/features/zero_tier/profile.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/zero_tier_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:yaml/yaml.dart';

const _settings = ZeroTierSettings(
  enabled: true,
  networkId: 'ab0123456789cdef',
  subnet: '10.20.30.42/24',
  dialerProxy: 'Existing group',
);

void main() {
  test(
    'the profile puts configured and managed subnets before subscription rules',
    () async {
      final profile = await prepareZeroTierProfile(
        _settings.copyWith(
          managedSubnets: ['10.20.30.0/24', '10.40.50.127/24', 'fd00::/64'],
        ),
        homeDirectory: () async => fail('a default planet needs no file'),
      );
      final result = await makeRealProfileTask(
        MakeRealProfileState(
          profileId: 1,
          profilesPath: 'profiles',
          rawConfig: {
            'proxy-groups': [
              {'name': 'ClashTier ZeroTier'},
              {'name': 'Existing group'},
            ],
            'rules': ['GEOIP,PRIVATE,DIRECT', 'MATCH,Existing group'],
          },
          realPatchConfig: const PatchClashConfig(),
          appendSystemDns: false,
          proxyGroups: [],
          rules: [],
          addedRules: [],
          defaultUA: 'test',
          zeroTier: profile,
        ),
      );
      final yaml = loadYaml(result.yaml) as YamlMap;
      expect(yaml['rules'], [
        'IP-CIDR,10.20.30.0/24,ClashTier ZeroTier 2,no-resolve',
        'IP-CIDR,10.40.50.0/24,ClashTier ZeroTier 2,no-resolve',
        'IP-CIDR6,fd00::/64,ClashTier ZeroTier 2,no-resolve',
        'GEOIP,PRIVATE,DIRECT',
        'MATCH,Existing group',
      ]);
      final proxy = (yaml['proxies'] as YamlList).single as YamlMap;
      expect(proxy['name'], 'ClashTier ZeroTier 2');
      expect(proxy['type'], 'zerotier');
      expect(proxy['network'], _settings.networkId);
      expect(proxy['dialer-proxy'], 'Existing group');
      expect(proxy.containsKey('identity-secret'), isFalse);
    },
  );

  test('a changed subscription cannot silently bypass a missing dialer', () {
    final config = <String, Object?>{};
    injectZeroTier(
      config,
      (settings: _settings, subnets: ['10.20.30.0/24'], planetPath: null),
      outbounds: const {'Other group'},
    );
    expect((config['proxies'] as List).single['dialer-proxy'], 'REJECT');
  });

  test('private route bypass keeps configured and managed subnets', () async {
    final settings = _settings.copyWith(managedSubnets: ['10.40.50.0/24']);
    final routes = await const Tun().vpnRouteAddress(
      bypassPrivateRoute: true,
      requiredRoutes: configuredZeroTierSubnets(settings),
    );
    expect(subtractCidrs(['10.20.30.0/24'], routes), isEmpty);
    expect(subtractCidrs(['10.20.31.0/24'], routes), ['10.20.31.0/24']);
    expect(subtractCidrs(['10.40.50.0/24'], routes), isEmpty);
    expect(subtractCidrs(['10.40.51.0/24'], routes), ['10.40.51.0/24']);
    expect(subtractCidrs(['192.168.0.0/16'], routes), ['192.168.0.0/16']);
    expect(
      await const Tun().vpnRouteAddress(
        bypassPrivateRoute: false,
        requiredRoutes: ['10.20.30.0/24', '10.40.50.0/24'],
      ),
      isEmpty,
    );
  });

  test('managed routes come from the configured network after assignment', () {
    ZeroTierStatus status(List<String> addresses) => ZeroTierStatus(
      networkId: _settings.networkId,
      nodeId: '1234567890',
      state: 'online',
      addresses: addresses,
      subnets: [
        '10.40.50.42/24',
        '10.20.30.0/24',
        '10.40.50.0/24',
        '0.0.0.0/0',
        '::/0',
        'bad subnet',
      ],
      peers: const [],
    );
    final assigned = status(['10.20.30.42']);
    expect(learnedZeroTierSubnets(_settings, assigned), [
      '10.20.30.0/24',
      '10.40.50.0/24',
    ]);
    expect(learnedZeroTierSubnets(_settings, status([])), isNull);
    expect(
      learnedZeroTierSubnets(
        _settings.copyWith(networkId: 'bacdef0123456789'),
        assigned,
      ),
      isNull,
    );
    expect(
      learnedZeroTierSubnets(_settings.copyWith(enabled: false), assigned),
      isNull,
    );
  });

  test(
    'planet content has a stable private path and new content a new path',
    () async {
      final directory = await Directory.systemTemp.createTemp('zt-profile-');
      addTearDown(() => directory.delete(recursive: true));
      final settings = _settings.copyWith(planet: base64Encode([1, 2, 3]));
      Future<ZeroTierProfile?> prepare(ZeroTierSettings value) =>
          prepareZeroTierProfile(
            value,
            homeDirectory: () async => directory.path,
          );

      final a = (await prepare(settings))!;
      final b = (await prepare(settings))!;
      final c = (await prepare(settings.copyWith(planet: base64Encode([4]))))!;
      expect(a.planetPath, b.planetPath);
      expect(a.planetPath, isNot(c.planetPath));
      expect(await File(join(directory.path, a.planetPath)).readAsBytes(), [
        1,
        2,
        3,
      ]);
      expect(await File(join(directory.path, c.planetPath)).readAsBytes(), [4]);
      expect(await prepare(settings.copyWith(enabled: false)), isNull);
    },
  );
}
