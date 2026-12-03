import 'package:fl_clash/common/task.dart';
import 'package:fl_clash/features/zero_tier/native_linux.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test(
    'native TAP addresses and routes are discovered without the daemon API',
    () {
      final network = LinuxZeroTierNetwork.fromKernel(
        [
          {
            'ifname': 'ztabcdef01',
            'flags': ['UP'],
            'linkinfo': {
              'info_kind': 'tun',
              'info_data': {'type': 'tap'},
            },
            'addr_info': [
              {'scope': 'global', 'local': '10.20.30.42', 'prefixlen': 24},
              {'scope': 'link', 'local': 'fe80::1', 'prefixlen': 64},
            ],
          },
          {
            'ifname': 'ztother',
            'flags': ['UP'],
            'linkinfo': {'info_kind': 'veth'},
          },
        ],
        [
          {'dev': 'ztabcdef01', 'dst': '10.20.30.0/24'},
          {
            'dev': 'ztabcdef01',
            'dst': '10.40.50.0/24',
            'gateway': '10.20.30.1',
          },
          {'dev': 'ztabcdef01', 'dst': 'fd40::20'},
          {'dev': 'ztabcdef01', 'dst': 'default'},
          {'dev': 'ztother', 'dst': '10.60.70.0/24'},
          {'dev': 'eth0', 'dst': '192.168.0.0/24'},
        ],
        serviceUid: 913,
      );

      expect(network?.addresses, ['10.20.30.42']);
      expect(network?.subnets, [
        '10.20.30.0/24',
        '10.40.50.0/24',
        'fd40::20/128',
      ]);
      expect(network?.serviceUid, 913);
    },
  );

  test(
    'Linux TUN preserves native ZeroTier routes and its socket owner',
    () async {
      final result = await makeRealProfileTask(
        const MakeRealProfileState(
          profilesPath: 'profiles',
          profileId: 1,
          rawConfig: {
            'tun': {
              'route-exclude-address': ['192.168.1.0/24'],
              'exclude-uid': [914],
            },
          },
          realPatchConfig: PatchClashConfig(tun: Tun(enable: true)),
          appendSystemDns: false,
          proxyGroups: [],
          rules: [],
          addedRules: [],
          defaultUA: 'test',
          linuxZeroTierSubnets: ['10.20.30.0/24', '10.40.50.0/24'],
          linuxZeroTierServiceUid: 913,
        ),
      );
      final tun = (loadYaml(result.yaml) as YamlMap)['tun'] as YamlMap;

      expect(tun['route-exclude-address'], [
        '192.168.1.0/24',
        '10.20.30.0/24',
        '10.40.50.0/24',
      ]);
      expect(tun['exclude-uid'], [914, 913]);
    },
  );
}
