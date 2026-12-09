import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/rocket/rocket_providers.dart';
import 'package:hiddify/features/rocket/rocket_ui.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hiddify/utils/number_formatters.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Data: the dashboard of the connection, as Karing shows it (run time, connections, traffic,
/// speed, the profile's usage), the routing mode, and the tools.
class RocketDataPage extends HookConsumerWidget {
  const RocketDataPage({super.key});

  static String _duration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    return '${h > 0 ? '$h:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final stats = ref.watch(statsNotifierProvider).value;
    final since = ref.watch(rocketUptimeProvider);
    final running = ref.watch(connectionNotifierProvider.select((s) => s.value?.isRunning ?? false));
    final active = ref.watch(activeProfileProvider).value;
    final region = ref.watch(ConfigOptions.region);

    // the run time counts every second while the page shows
    final tick = useState(0);
    useEffect(() {
      final timer = Timer.periodic(const Duration(seconds: 1), (_) => tick.value++);
      return timer.cancel;
    }, const []);

    final up = stats?.uplink.toInt() ?? 0;
    final down = stats?.downlink.toInt() ?? 0;
    final upTotal = stats?.uplinkTotal.toInt() ?? 0;
    final downTotal = stats?.downlinkTotal.toInt() ?? 0;
    final connections = (stats?.connectionsOut ?? 0) + (stats?.connectionsIn ?? 0);
    final runTime = since == null || !running ? '—' : _duration(DateTime.now().difference(since));

    Widget pair(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: a),
            const SizedBox(width: 12),
            Expanded(child: b),
          ],
        ),
      ),
    );

    Future<void> setRule(bool rule) async {
      final prefs = ref.read(sharedPreferencesProvider).requireValue;
      final current = ref.read(ConfigOptions.region);
      if (rule == (current != Region.other)) return;
      if (rule) {
        await ref.read(ConfigOptions.region.notifier).update(rocketRuleRegion(prefs));
      } else {
        await saveRocketRuleRegion(prefs, current);
        await ref.read(ConfigOptions.region.notifier).update(Region.other);
      }
    }

    return RocketPage(
      title: 'Data',
      children: [
        pair(
          RocketTile(icon: Icons.timer_outlined, label: 'Run duration', lines: [runTime]),
          RocketTile(icon: Icons.lan_outlined, label: 'Connections', lines: ['$connections']),
        ),
        pair(
          RocketTile(icon: Icons.data_usage_rounded, label: 'Total traffic', lines: ['↑ ${upTotal.size()}', '↓ ${downTotal.size()}']),
          RocketTile(icon: Icons.speed_rounded, label: 'Speed', lines: ['↑ ${up.speed()}', '↓ ${down.speed()}']),
        ),
        _ProfileCard(profile: active),
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Rule'), icon: Icon(Icons.alt_route_rounded)),
              ButtonSegment(value: false, label: Text('Global'), icon: Icon(Icons.public_rounded)),
            ],
            selected: {region != Region.other},
            onSelectionChanged: (s) => setRule(s.first),
          ),
        ),
        RocketGroup(
          header: 'Tools',
          children: [
            RocketRow(icon: Icons.description_outlined, title: t.pages.logs.title, onTap: () => context.goNamed('logs')),
            RocketRow(
              icon: Icons.monitor_heart_outlined,
              title: 'Connection health',
              onTap: () => ref.read(bottomSheetsNotifierProvider.notifier).showConnectionHealth(),
            ),
            RocketRow(icon: Icons.view_list_rounded, title: t.pages.proxies.title, onTap: () => context.goNamed('proxies')),
            RocketRow(icon: Icons.policy_outlined, title: t.pages.leakTest.title, onTap: () => context.goNamed('leakTest')),
            RocketRow(
              icon: Icons.memory_rounded,
              title: 'Engine memory',
              value: running ? (stats?.memory.toInt() ?? 0).size() : '—',
              chevron: false,
            ),
          ],
        ),
        RocketGroup(
          header: 'App',
          children: [
            RocketRow(icon: Icons.info_outline_rounded, title: t.pages.about.title, onTap: () => context.goNamed('about')),
          ],
        ),
      ],
    );
  }
}

/// The profile in use and what its subscription has used and has left.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});

  final ProfileEntity? profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final muted = Rocket.muted(context);
    final info = p is RemoteProfileEntity ? p.subInfo : null;
    final lines = <Widget>[];
    if (p == null) {
      lines.add(Text('No profile in use', style: TextStyle(color: muted)));
    } else {
      lines.add(Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)));
      if (info != null) {
        final infinite = info.total <= 0 || info.total.isInfinitSize();
        final expire = info.expire;
        final noExpire = expire.year >= 2100 || expire.year <= 1971;
        lines
          ..add(const SizedBox(height: 6))
          ..add(Text('↑ ${info.upload.size()}   ↓ ${info.download.size()}   /   ${infinite ? '∞' : info.total.size()}'))
          ..add(
            Text(
              noExpire
                  ? 'No expiry'
                  : '${info.isExpired ? 'Expired' : 'Expires'} ${expire.year}-${expire.month.toString().padLeft(2, '0')}-${expire.day.toString().padLeft(2, '0')}'
                        '${info.isExpired ? '' : ' (${info.remaining.inDays} days)'}',
              style: TextStyle(color: info.isExpired || (!noExpire && info.remaining.inDays < 3) ? Rocket.bad : muted),
            ),
          );
        if (!infinite) {
          lines
            ..add(const SizedBox(height: 8))
            ..add(
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: info.ratio,
                  minHeight: 4,
                  backgroundColor: Rocket.divider(context),
                  color: info.ratio > 0.9 ? Rocket.bad : Rocket.accent,
                ),
              ),
            );
        }
      } else {
        lines.add(Text(p is RemoteProfileEntity ? 'The subscription sends no usage' : 'Local config', style: TextStyle(color: muted)));
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Rocket.card(context),
        borderRadius: BorderRadius.circular(Rocket.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.goNamed('profiles'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.article_outlined, size: 16, color: muted),
                    const SizedBox(width: 6),
                    Text('Current profile', style: TextStyle(color: muted, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 8),
                ...lines,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
