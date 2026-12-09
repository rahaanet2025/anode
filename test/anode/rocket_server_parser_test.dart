import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/rocket/rocket_server_parser.dart';

const _config = '''
{
  "outbounds": [
    {"type": "selector", "tag": "select", "outbounds": ["a"]},
    {"type": "urltest", "tag": "lowest", "outbounds": ["a"]},
    {"type": "vless", "tag": "\u{1F1E9}\u{1F1EA} Germany § 0", "server": "de.example.com", "server_port": 443,
     "transport": {"type": "ws", "path": "/"}},
    {"type": "vless", "tag": "plain", "server": "1.2.3.4", "server_port": 8443},
    {"type": "hysteria2", "tag": "hy2", "server": "hy.example.com", "server_port": 8443},
    {"type": "mieru", "tag": "mieru-27459", "server": "m.example.com",
     "portBindings": [{"port": 27459, "protocol": "UDP"}]},
    {"type": "trusttunnel", "tag": "tt", "server": "t.example.com", "server_port": 443, "quic": true},
    {"type": "shadowsocks", "tag": "hidden §hide§", "server": "x", "server_port": 1},
    {"type": "direct", "tag": "direct"},
    {"type": "dns", "tag": "dns-out"}
  ],
  "endpoints": [
    {"type": "wireguard", "tag": "wg", "peers": [{"address": "w.example.com", "port": 51820}]}
  ]
}
''';

void main() {
  final servers = parseRocketServers(_config);

  test('lists the servers and leaves out groups, built-ins and hidden ones', () {
    expect(servers.map((s) => s.tag).toList(), [
      '\u{1F1E9}\u{1F1EA} Germany § 0',
      'plain',
      'hy2',
      'mieru-27459',
      'tt',
      'wg',
    ]);
  });

  test('reads the flag, the name and the protocol line', () {
    final de = servers.first;
    expect(de.flag, '\u{1F1E9}\u{1F1EA}');
    expect(de.name, 'Germany');
    expect(de.detail, 'VLESS / WS');
    expect(de.host, 'de.example.com');
    expect(de.port, 443);
    expect(servers[1].detail, 'VLESS / TCP');
    expect(servers[1].flag, isNull);
  });

  test('knows which servers a TCP ping can not reach', () {
    expect(servers.firstWhere((s) => s.tag == 'hy2').udpOnly, isTrue);
    expect(servers.firstWhere((s) => s.tag == 'hy2').detail, 'HYSTERIA2 / QUIC');
    final mieru = servers.firstWhere((s) => s.tag == 'mieru-27459');
    expect(mieru.port, 27459);
    expect(mieru.detail, 'MIERU / UDP');
    expect(mieru.udpOnly, isTrue);
    expect(servers.firstWhere((s) => s.tag == 'tt').detail, 'TRUSTTUNNEL / QUIC');
    final wg = servers.firstWhere((s) => s.tag == 'wg');
    expect((wg.host, wg.port), ('w.example.com', 51820));
    expect(wg.udpOnly, isTrue);
  });

  test('a config that is not JSON has no servers', () {
    expect(parseRocketServers('vless://not-json'), isEmpty);
    expect(parseRocketServers('[]'), isEmpty);
  });
}
