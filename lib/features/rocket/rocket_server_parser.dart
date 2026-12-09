import 'dart:convert';

/// A server of a profile, read from the profile's config (the sing-box JSON the core built from
/// the subscription): enough to list it while disconnected and to reach it for a ping.
class RocketServer {
  const RocketServer({
    required this.tag,
    required this.type,
    this.transport,
    this.host,
    this.port,
  });

  /// The tag the core knows the server by; select it with this.
  final String tag;

  /// The sing-box type: vless, hysteria2, mieru, ...
  final String type;

  /// The transport, lower case, where the protocol has a choice of them: tcp, ws, grpc, xhttp,
  /// udp (mieru), quic (TrustTunnel), ...; null when it has none.
  final String? transport;

  final String? host;
  final int? port;

  /// Runs over UDP only: a TCP ping says nothing about it.
  bool get udpOnly => _udpTypes.contains(type) || transport == 'udp' || transport == 'quic';

  /// The name without its flag and without the core's `§...` markers.
  String get name {
    var name = tag;
    final marker = name.indexOf('§');
    if (marker > 0) name = name.substring(0, marker);
    final flag = this.flag;
    if (flag != null) name = name.replaceFirst(flag, '');
    name = name.trim();
    return name.isEmpty ? tag : name;
  }

  /// The country flag the name starts with, if any (two regional indicator letters).
  String? get flag {
    final runes = tag.trimLeft().runes.take(2).toList();
    bool indicator(int r) => r >= 0x1F1E6 && r <= 0x1F1FF;
    if (runes.length == 2 && indicator(runes[0]) && indicator(runes[1])) return String.fromCharCodes(runes);
    return null;
  }

  /// SHADOWSOCKS, VLESS, HYSTERIA2, ...: as Shadowrocket names them under a server.
  String get protocolLabel => _protocolNames[type] ?? type.toUpperCase();

  String get transportLabel {
    final t = transport;
    if (t != null) return _transportNames[t] ?? t.toUpperCase();
    if (_quicTypes.contains(type)) return 'QUIC';
    if (_udpTypes.contains(type)) return 'UDP';
    return 'TCP';
  }

  /// `VLESS / WS`, `HYSTERIA2 / QUIC`, ...
  String get detail => '$protocolLabel / $transportLabel';
}

const _notServers = {'block', 'selector', 'urltest', 'custom', 'dns', 'direct'};
const _builtInTags = {'direct', 'bypass', 'block', 'select', 'lowest', 'balance', 'dns-out'};
const _quicTypes = {'hysteria', 'hysteria2', 'tuic', 'juicity', 'shadowquic', 'masque'};
const _udpTypes = {..._quicTypes, 'wireguard', 'awg', 'warp'};

const _protocolNames = {
  'shadowsocks': 'SHADOWSOCKS',
  'shadowsocksr': 'SHADOWSOCKSR',
  'vless': 'VLESS',
  'vmess': 'VMESS',
  'trojan': 'TROJAN',
  'hysteria': 'HYSTERIA',
  'hysteria2': 'HYSTERIA2',
  'tuic': 'TUIC',
  'naive': 'NAIVE',
  'anytls': 'ANYTLS',
  'mieru': 'MIERU',
  'sudoku': 'SUDOKU',
  'trusttunnel': 'TRUSTTUNNEL',
  'wireguard': 'WIREGUARD',
  'awg': 'AMNEZIAWG',
  'warp': 'WARP',
  'ssh': 'SSH',
  'http': 'HTTP',
  'socks': 'SOCKS5',
  'shadowtls': 'SHADOWTLS',
  'juicity': 'JUICITY',
  'snell': 'SNELL',
  'shadowquic': 'SHADOWQUIC',
  'masque': 'MASQUE',
  'tor': 'TOR',
  'psiphon': 'PSIPHON',
  'openvpn': 'OPENVPN',
  'openconnect': 'OPENCONNECT',
};

const _transportNames = {
  'tcp': 'TCP',
  'udp': 'UDP',
  'ws': 'WS',
  'grpc': 'gRPC',
  'http': 'HTTP',
  'h2': 'H2',
  'httpupgrade': 'HTTPUpgrade',
  'xhttp': 'XHTTP',
  'quic': 'QUIC',
  'kcp': 'mKCP',
  'mkcp': 'mKCP',
};

int? _int(Object? value) => switch (value) {
  int v => v,
  num v => v.toInt(),
  String v => int.tryParse(v),
  _ => null,
};

String? _transportOf(Map<dynamic, dynamic> out) {
  final type = out['type'];
  switch (type) {
    case 'vless' || 'vmess' || 'trojan':
      final transport = out['transport'];
      final t = (transport is Map ? transport['type'] as String? : null)?.toLowerCase() ?? '';
      return t.isEmpty || t == 'raw' ? 'tcp' : t;
    case 'mieru':
      final bindings = out['portBindings'];
      final protocol = bindings is List && bindings.isNotEmpty && bindings.first is Map
          ? (bindings.first as Map)['protocol'] as String?
          : null;
      return (protocol ?? 'tcp').toLowerCase();
    case 'trusttunnel':
      return out['quic'] == true ? 'quic' : 'h2';
  }
  return null;
}

(String?, int?) _addressOf(Map<dynamic, dynamic> out) {
  var host = out['server'] as String?;
  var port = _int(out['server_port']);
  final bindings = out['portBindings'];
  if (port == null && bindings is List && bindings.isNotEmpty && bindings.first is Map) {
    port = _int((bindings.first as Map)['port']);
  }
  final peers = out['peers'];
  if ((host == null || port == null) && peers is List && peers.isNotEmpty && peers.first is Map) {
    final peer = peers.first as Map;
    host ??= (peer['address'] ?? peer['server']) as String?;
    port ??= _int(peer['port'] ?? peer['server_port']);
  }
  return (host, port);
}

/// The servers of a profile's [config], in its order; none when it can not be read.
List<RocketServer> parseRocketServers(String config) {
  final Object? json;
  try {
    json = jsonDecode(config);
  } on FormatException {
    return const [];
  }
  if (json is! Map) return const [];
  final servers = <RocketServer>[];
  for (final key in const ['outbounds', 'endpoints']) {
    final list = json[key];
    if (list is! List) continue;
    for (final out in list) {
      if (out is! Map) continue;
      final tag = out['tag'] as String? ?? '';
      final type = out['type'] as String? ?? '';
      if (tag.isEmpty || _notServers.contains(type) || _builtInTags.contains(tag) || tag.contains('§hide§')) continue;
      final (host, port) = _addressOf(out);
      servers.add(RocketServer(tag: tag, type: type, transport: _transportOf(out), host: host, port: port));
    }
  }
  return servers;
}
