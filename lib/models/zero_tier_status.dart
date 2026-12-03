typedef ZeroTierPeer = ({String nodeId, String link});

class ZeroTierStatus {
  const ZeroTierStatus({
    required this.networkId,
    required this.nodeId,
    required this.state,
    required this.addresses,
    required this.subnets,
    required this.peers,
    this.error,
  });

  final String networkId;
  final String nodeId;
  final String state;
  final List<String> addresses;
  final List<String> subnets;
  final List<ZeroTierPeer> peers;
  final String? error;

  factory ZeroTierStatus.fromJson(Map<String, Object?> json) {
    return ZeroTierStatus(
      networkId: json['network-id'] as String,
      nodeId: json['node-id'] as String,
      state: json['state'] as String,
      addresses: (json['addresses'] as List<Object?>?)?.cast<String>() ?? [],
      subnets: (json['subnets'] as List<Object?>?)?.cast<String>() ?? [],
      peers: [
        for (final peer in json['peers'] as List<Object?>? ?? [])
          if (peer case {
            'node-id': final String nodeId,
            'link': final String link,
          })
            (nodeId: nodeId, link: link),
      ],
      error: json['error'] as String?,
    );
  }
}
