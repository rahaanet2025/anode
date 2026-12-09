import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/rocket/rocket_server_parser.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The servers of a profile, read from its config file: (profile id, its last update in ms), so
/// an update reads them again. None while the file can not be read.
final rocketServersProvider = FutureProvider.autoDispose.family<List<RocketServer>, (String, int)>((ref, key) async {
  final file = ref.watch(profilePathResolverProvider).file(key.$1);
  if (!file.existsSync()) return const <RocketServer>[];
  return parseRocketServersInBackground(await file.readAsString());
});

/// [parseRocketServers] off the UI thread. A function of its own, so the closure sent to the
/// isolate holds the text alone.
Future<List<RocketServer>> parseRocketServersInBackground(String content) =>
    Isolate.run(() => parseRocketServers(content));

/// A ping in [RocketPings]: above 0 the milliseconds; else one of these.
const pingTesting = 0;
const pingTimeout = -1;
const pingUdp = -2;

/// The pings of the servers while disconnected: the time a TCP connection to the server takes, as
/// Shadowrocket's TCP test. A server on UDP alone (Hysteria2, TUIC, WireGuard, ...) gets
/// [pingUdp]: connected, the core's own test covers every server.
class RocketPings extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {};

  static String key(String profileId, String tag) => '$profileId\u0000$tag';

  static bool _reachable(RocketServer s) => !s.udpOnly && s.host != null && s.port != null;

  Future<void> test(String profileId, List<RocketServer> servers) async {
    state = {
      ...state,
      for (final s in servers) key(profileId, s.tag): _reachable(s) ? pingTesting : pingUdp,
    };
    final tcp = servers.where(_reachable).toList();
    var next = 0;
    Future<void> worker() async {
      while (next < tcp.length) {
        final s = tcp[next++];
        final ms = await _tcpPing(s.host!, s.port!);
        state = {...state, key(profileId, s.tag): ms};
      }
    }

    await Future.wait([for (var i = 0; i < 8; i++) worker()]);
  }
}

Future<int> _tcpPing(String host, int port) async {
  final watch = Stopwatch()..start();
  try {
    final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 3));
    watch.stop();
    socket.destroy();
    return watch.elapsedMilliseconds.clamp(1, 64999);
  } catch (_) {
    return pingTimeout;
  }
}

final rocketPingsProvider = NotifierProvider<RocketPings, Map<String, int>>(RocketPings.new);

const _selectionPrefix = 'rocket_selected_';

/// The server the user picked in each profile (profile id to tag), kept across runs: the core
/// takes it once the profile runs.
class RocketSelection extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    final prefs = ref.watch(sharedPreferencesProvider).requireValue;
    return {
      for (final k in prefs.getKeys())
        if (k.startsWith(_selectionPrefix) && prefs.getString(k) != null)
          k.substring(_selectionPrefix.length): prefs.getString(k)!,
    };
  }

  Future<void> select(String profileId, String tag) async {
    state = {...state, profileId: tag};
    await ref.read(sharedPreferencesProvider).requireValue.setString('$_selectionPrefix$profileId', tag);
  }
}

final rocketSelectionProvider = NotifierProvider<RocketSelection, Map<String, String>>(RocketSelection.new);

/// Since when the connection runs; null while it does not.
class RocketUptime extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    ref.listen(connectionNotifierProvider, (_, next) {
      final status = next.value;
      if (status == null) return;
      if (status.isRunning) {
        state ??= DateTime.now();
      } else if (status.isDisconnected) {
        state = null;
      }
    });
    final running = ref.read(connectionNotifierProvider).value?.isRunning ?? false;
    return running ? DateTime.now() : null;
  }
}

final rocketUptimeProvider = NotifierProvider<RocketUptime, DateTime?>(RocketUptime.new);

const _ruleRegionKey = 'rocket_rule_region';

/// The region of the Rule mode: the one the user had before switching to Global, Iran at first.
Region rocketRuleRegion(SharedPreferences prefs) {
  final saved = prefs.getString(_ruleRegionKey);
  return Region.values.where((r) => r.name == saved && r != Region.other).firstOrNull ?? Region.ir;
}

Future<void> saveRocketRuleRegion(SharedPreferences prefs, Region region) async {
  if (region == Region.other) return;
  await prefs.setString(_ruleRegionKey, region.name);
}
