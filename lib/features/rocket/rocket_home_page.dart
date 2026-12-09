import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/failures.dart';
import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/profile/notifier/profile_notifier.dart';
import 'package:hiddify/features/profile/overview/profiles_notifier.dart';
import 'package:hiddify/features/profile/overview/profiles_update_dialog.dart';
import 'package:hiddify/features/proxy/overview/proxies_overview_notifier.dart';
import 'package:hiddify/features/rocket/rocket_providers.dart';
import 'package:hiddify/features/rocket/rocket_server_parser.dart';
import 'package:hiddify/features/rocket/rocket_ui.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/utils/number_formatters.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Home, as Shadowrocket lays it out: the switch, the routing and the connectivity test on top,
/// then every subscription with its servers, each folding open with a tap, and the usage its
/// server reports under its name.
class RocketHomePage extends HookConsumerWidget {
  const RocketHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final profiles = ref.watch(profilesNotifierProvider);
    final running = ref.watch(connectionNotifierProvider.select((s) => s.value?.isRunning ?? false));
    final group = ref.watch(proxiesOverviewNotifierProvider).value;

    // the active profile is open unless folded; the others are folded unless opened
    final opened = useState<Set<String>>(const {});
    final foldedActive = useState<Set<String>>(const {});
    final sortByPing = useState(false);
    final testing = useState(false);
    final applied = useRef(<String>{});

    // Once the profile runs, the core takes the server picked while it did not run.
    ref.listen(proxiesOverviewNotifierProvider, (_, next) {
      final g = next.value;
      if (g == null || !g.selectable) return;
      final active = ref.read(activeProfileProvider).value;
      if (active == null) return;
      final wanted = ref.read(rocketSelectionProvider)[active.id];
      if (wanted == null || wanted == g.selected || !g.items.any((e) => e.tag == wanted)) return;
      if (!applied.value.add('${active.id}|$wanted')) return;
      ref.read(proxiesOverviewNotifierProvider.notifier).changeProxy(g.tag, wanted);
    });

    Future<void> test() async {
      if (testing.value) return;
      testing.value = true;
      try {
        await runConnectivityTest(ref);
      } finally {
        if (context.mounted) testing.value = false;
      }
    }

    final list = <Widget>[
      _ControlGroup(testing: testing.value, onTest: test),
      _Toolbar(
        sortByPing: sortByPing.value,
        onSort: () => sortByPing.value = !sortByPing.value,
        onTest: test,
      ),
    ];
    switch (profiles) {
      case AsyncData(:final value) when value.isEmpty:
        list.add(const _EmptyHint());
      case AsyncData(:final value):
        for (final profile in value) {
          final open = profile.active ? !foldedActive.value.contains(profile.id) : opened.value.contains(profile.id);
          list.add(
            _SubscriptionSection(
              key: ValueKey(profile.id),
              profile: profile,
              group: profile.active && running ? group : null,
              expanded: open,
              sortByPing: sortByPing.value,
              onToggle: () {
                if (profile.active) {
                  final s = {...foldedActive.value};
                  if (!s.remove(profile.id)) s.add(profile.id);
                  foldedActive.value = s;
                } else {
                  final s = {...opened.value};
                  if (!s.remove(profile.id)) s.add(profile.id);
                  opened.value = s;
                }
              },
            ),
          );
        }
        list.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Tap a subscription to fold and unfold its servers.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Rocket.muted(context), fontSize: 12),
            ),
          ),
        );
      case AsyncError(:final error):
        list.add(Padding(padding: const EdgeInsets.all(16), child: Text(t.presentShortError(error))));
      default:
        list.add(const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())));
    }

    final sheets = ref.read(bottomSheetsNotifierProvider.notifier);
    return RocketPage(
      title: t.common.appTitle,
      leading: IconButton(
        tooltip: t.pages.profiles.add,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        onPressed: () => sheets.showAddProfile(),
      ),
      actions: [
        IconButton(
          tooltip: t.pages.profiles.add,
          icon: const Icon(Icons.add_rounded),
          onPressed: () => sheets.showAddProfile(),
        ),
        const SizedBox(width: 4),
      ],
      children: list,
    );
  }
}

/// Tests every server: through the core while connected (its URL test, the real path), else a
/// TCP connection to each server of every profile.
Future<void> runConnectivityTest(WidgetRef ref) async {
  final running = ref.read(connectionNotifierProvider).value?.isRunning ?? false;
  final group = ref.read(proxiesOverviewNotifierProvider).value;
  if (running && group != null) {
    await ref.read(proxiesOverviewNotifierProvider.notifier).urlTest(group.tag);
  }
  final profiles = ref.read(profilesNotifierProvider).value ?? const <ProfileEntity>[];
  final paths = ref.read(profilePathResolverProvider);
  final pings = ref.read(rocketPingsProvider.notifier);
  await Future.wait([
    for (final profile in profiles)
      if (!(running && profile.active))
        () async {
          final file = paths.file(profile.id);
          if (!file.existsSync()) return;
          final servers = await parseRocketServersInBackground(await file.readAsString());
          await pings.test(profile.id, servers);
        }(),
  ]);
}

/// The switch, the routing mode and the connectivity test.
class _ControlGroup extends ConsumerWidget {
  const _ControlGroup({required this.testing, required this.onTest});

  final bool testing;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final status = ref.watch(connectionNotifierProvider);
    final holdToStop = ref.watch(ConfigOptions.killSwitchHoldToStop);
    final region = ref.watch(ConfigOptions.region);
    final outbound = ref.watch(statsNotifierProvider.select((s) => s.value?.currentOutbound ?? ''));
    final notifier = ref.read(connectionNotifierProvider.notifier);

    final value = status.value;
    final on = switch (value) {
      Connected() || Waiting() || NoAvailableProxies() || HotReloading() || Connecting() => true,
      _ => false,
    };
    final label = switch (status) {
      AsyncError() => 'Connection failed',
      AsyncData(value: Disconnected(connectionFailure: _?)) => 'Connection failed',
      AsyncData(value: Disconnected()) => 'Not Connected',
      AsyncData(value: Connected()) => 'Connected',
      AsyncData(:final value) => value.present(t),
      _ => '…',
    };
    final failure = switch (status) {
      AsyncError(:final error) => t.presentShortError(error),
      AsyncData(value: Disconnected(connectionFailure: final f?)) => t.presentShortError(f),
      _ => null,
    };

    Future<void> toggle() async {
      switch (status) {
        case AsyncData(value: Disconnected()) || AsyncError():
          final dialogs = ref.read(dialogNotifierProvider.notifier);
          if (ref.read(activeProfileProvider).value == null) {
            await dialogs.showNoActiveProfile();
            await ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile();
            return;
          }
          if (await dialogs.showExperimentalFeatureNotice()) await notifier.toggleConnection();
        case AsyncData(value: Disconnecting()) || AsyncLoading():
          return;
        default:
          // with the kill switch, a tap does not stop: a long press does
          if (holdToStop) {
            ref.read(inAppNotificationControllerProvider).showInfoToast(t.pages.killSwitch.stopHint);
            return;
          }
          await notifier.toggleConnection();
      }
    }

    final busy = value == null || value is Disconnecting;
    return RocketGroup(
      children: [
        RocketRow(
          icon: Icons.rocket_launch_rounded,
          iconColor: on ? Rocket.good : Rocket.accent,
          title: label,
          subtitle: failure ?? (value is Connected && outbound.isNotEmpty ? outbound : null),
          chevron: false,
          onTap: busy ? null : toggle,
          onLongPress: holdToStop && on ? notifier.toggleConnection : null,
          trailing: Switch(value: on, onChanged: busy ? null : (_) => toggle()),
        ),
        RocketRow(
          icon: Icons.public_rounded,
          title: 'Global Routing',
          value: region == Region.other ? 'Proxy' : 'Rule',
          subtitle: region == Region.other
              ? 'Everything through the server'
              : '${region.presentName(t)} sites direct, the rest through the server',
          onTap: () => showRoutingSheet(context),
        ),
        RocketRow(
          icon: Icons.speed_rounded,
          title: 'Connectivity Test',
          subtitle: on ? 'Through the connection, every server' : 'TCP connect time to every server',
          chevron: false,
          onTap: testing ? null : onTest,
          trailing: testing
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.play_circle_outline_rounded, color: Rocket.accent),
        ),
      ],
    );
  }
}

/// The small actions above the subscriptions.
class _Toolbar extends ConsumerWidget {
  const _Toolbar({required this.sortByPing, required this.onSort, required this.onTest});

  final bool sortByPing;
  final VoidCallback onSort;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final muted = Rocket.muted(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          IconButton(
            tooltip: sortByPing ? 'In subscription order' : 'Fastest first',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.sort_rounded, color: sortByPing ? Rocket.accent : muted),
            onPressed: onSort,
          ),
          IconButton(
            tooltip: t.pages.profiles.updateSubscriptions,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.sync_rounded, color: muted),
            onPressed: () => startProfilesUpdate(ref),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_horiz_rounded, color: muted),
            onSelected: (choice) {
              switch (choice) {
                case 'test':
                  onTest();
                case 'proxies':
                  context.goNamed('proxies');
                case 'leak':
                  context.goNamed('leakTest');
                case 'quick':
                  ref.read(bottomSheetsNotifierProvider.notifier).showQuickSettings();
                case 'health':
                  ref.read(bottomSheetsNotifierProvider.notifier).showConnectionHealth();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'test', child: Text('Test all servers')),
              PopupMenuItem(value: 'proxies', child: Text(t.pages.proxies.title)),
              PopupMenuItem(value: 'quick', child: Text(t.pages.home.quickSettings)),
              const PopupMenuItem(value: 'health', child: Text('Connection health')),
              PopupMenuItem(value: 'leak', child: Text(t.pages.leakTest.title)),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends ConsumerWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RocketGroup(
      footer: 'A subscription link, a QR code, a config file, or one server link (vless://, hy2://, mieru://, tt://, ...).',
      children: [
        RocketRow(
          icon: Icons.add_circle_outline_rounded,
          title: 'Add a subscription',
          onTap: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
        ),
      ],
    );
  }
}

/// A subscription: its name and what it has used and has left, as Karing shows it, then its
/// servers when open.
class _SubscriptionSection extends ConsumerWidget {
  const _SubscriptionSection({
    super.key,
    required this.profile,
    required this.group,
    required this.expanded,
    required this.sortByPing,
    required this.onToggle,
  });

  final ProfileEntity profile;

  /// The core's group while this profile runs, with its pings and its selected server.
  final OutboundGroup? group;
  final bool expanded;
  final bool sortByPing;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = expanded
        ? ref.watch(rocketServersProvider((profile.id, profile.lastUpdate.millisecondsSinceEpoch)))
        : null;
    final pings = ref.watch(rocketPingsProvider);
    final selected = group?.selected ?? ref.watch(rocketSelectionProvider)[profile.id];

    int? pingOf(RocketServer s) {
      final item = group?.items.where((e) => e.tag == s.tag).firstOrNull;
      if (item != null) {
        final delay = item.urlTestDelay;
        if (delay > 0 && delay < 65000) return delay;
        if (delay >= 65000) return pingTimeout;
      }
      return pings[RocketPings.key(profile.id, s.tag)];
    }

    final rows = <Widget>[_SubscriptionHeader(profile: profile, expanded: expanded, onToggle: onToggle)];
    if (expanded) {
      // while it runs, the core's automatic picks (lowest ping, balance) come first
      for (final item in group?.items ?? const <OutboundInfo>[]) {
        if (!item.isGroup) continue;
        rows.add(
          _AutoRow(
            item: item,
            selected: item.tag == selected,
            onTap: () async {
              await ref.read(rocketSelectionProvider.notifier).select(profile.id, item.tag);
              await ref.read(proxiesOverviewNotifierProvider.notifier).changeProxy(group!.tag, item.tag);
            },
          ),
        );
      }
      switch (servers) {
        case AsyncData(:final value):
          final ordered = [...value];
          if (sortByPing) {
            int rank(RocketServer s) {
              final p = pingOf(s);
              return p != null && p > 0 ? p : 1 << 30;
            }

            ordered.sort((a, b) => rank(a).compareTo(rank(b)));
          }
          if (ordered.isEmpty) {
            rows.add(const RocketRow(title: 'No servers', subtitle: 'Update the subscription, or open its details'));
          }
          for (final server in ordered) {
            rows.add(
              _ServerRow(
                profile: profile,
                server: server,
                ping: pingOf(server),
                selected: server.tag == selected,
                group: group,
              ),
            );
          }
        case AsyncError(:final error):
          rows.add(RocketRow(title: 'Can not read the servers', subtitle: '$error'));
        case _:
          rows.add(const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())));
      }
    }
    return RocketGroup(children: rows);
  }
}

String _expireText(SubscriptionInfo info) {
  final expire = info.expire;
  if (expire.year >= 2100 || expire.year <= 1971) return '∞';
  final days = info.remaining.inDays;
  final date = '${expire.year}-${expire.month.toString().padLeft(2, '0')}-${expire.day.toString().padLeft(2, '0')}';
  if (info.isExpired) return 'expired $date';
  return '$date ($days d)';
}

String _ago(DateTime time) {
  final d = DateTime.now().difference(time);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

class _SubscriptionHeader extends ConsumerWidget {
  const _SubscriptionHeader({required this.profile, required this.expanded, required this.onToggle});

  final ProfileEntity profile;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Rocket.muted(context);
    final remote = profile is RemoteProfileEntity ? profile as RemoteProfileEntity : null;
    final info = remote?.subInfo;
    final updating = remote != null && ref.watch(updateProfileNotifierProvider(profile.id)).isLoading;

    final String usage;
    double? ratio;
    var warn = false;
    if (info != null) {
      final total = info.total <= 0 || info.total.isInfinitSize() ? '∞' : info.total.size();
      usage = '↑ ${info.upload.size()}  ↓ ${info.download.size()}  ·  $total  ·  ${_expireText(info)}';
      if (total != '∞') ratio = info.ratio;
      warn = info.isExpired || (ratio != null && ratio > 0.9);
    } else {
      usage = remote != null ? 'Updated ${_ago(profile.lastUpdate)}' : 'Local config';
    }

    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnimatedRotation(
                  turns: expanded ? 0 : -0.25,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more_rounded, color: Rocket.accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (profile.active) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.check_circle_rounded, size: 16, color: Rocket.accent),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        usage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: warn ? Rocket.bad : muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (remote != null)
                  IconButton(
                    tooltip: 'Update',
                    visualDensity: VisualDensity.compact,
                    onPressed: updating
                        ? null
                        : () => ref.read(updateProfileNotifierProvider(profile.id).notifier).updateProfile(remote),
                    icon: updating
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.refresh_rounded, color: Rocket.accent),
                  ),
                IconButton(
                  tooltip: 'Details',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => context.goNamed('profileDetails', pathParameters: {'id': profile.id}),
                  icon: const Icon(Icons.info_outline_rounded, color: Rocket.accent),
                ),
              ],
            ),
            if (ratio != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 6, 12, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 3,
                    backgroundColor: Rocket.divider(context),
                    color: warn ? Rocket.bad : Rocket.accent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The core's automatic choice in a running profile: lowest ping, balance.
class _AutoRow extends StatelessWidget {
  const _AutoRow({required this.item, required this.selected, required this.onTap});

  final OutboundInfo item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = item.tagDisplay.isNotEmpty ? item.tagDisplay : item.tag;
    final picked = item.groupSelectedTagDisplay.isNotEmpty ? item.groupSelectedTagDisplay : item.groupSelectedTag;
    return RocketRow(
      leading: _Lead(selected: selected, child: const Icon(Icons.auto_awesome_rounded, size: 20, color: Rocket.accent)),
      title: name,
      subtitle: picked.isNotEmpty ? 'AUTO → $picked' : 'AUTO',
      chevron: false,
      onTap: onTap,
      trailing: _PingText(ping: item.urlTestDelay > 0 && item.urlTestDelay < 65000 ? item.urlTestDelay : null),
    );
  }
}

/// The dot of the selected server beside the flag, as Shadowrocket marks it.
class _Lead extends StatelessWidget {
  const _Lead({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 26,
      height: 26,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          child,
          if (selected)
            const Positioned(
              left: -10,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Rocket.fair, shape: BoxShape.circle),
                child: SizedBox.square(dimension: 7),
              ),
            ),
        ],
      ),
    );
  }
}

class _PingText extends StatelessWidget {
  const _PingText({required this.ping});

  final int? ping;

  @override
  Widget build(BuildContext context) {
    final p = ping;
    if (p == null) return const SizedBox(width: 8);
    if (p == pingTesting) {
      return const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 1.6));
    }
    final (text, color) = switch (p) {
      pingTimeout => ('Timeout', Rocket.bad),
      pingUdp => ('UDP', Rocket.muted(context)),
      _ => ('${p}ms', Rocket.ping(p)),
    };
    return Text(text, style: TextStyle(color: color, fontSize: 13));
  }
}

class _ServerRow extends ConsumerWidget {
  const _ServerRow({
    required this.profile,
    required this.server,
    required this.ping,
    required this.selected,
    required this.group,
  });

  final ProfileEntity profile;
  final RocketServer server;
  final int? ping;
  final bool selected;
  final OutboundGroup? group;

  Future<void> _select(WidgetRef ref) async {
    await ref.read(rocketSelectionProvider.notifier).select(profile.id, server.tag);
    if (!profile.active) {
      // the core restarts on the new profile, and takes the server as soon as it runs
      await ref.read(profilesNotifierProvider.notifier).selectActiveProfile(profile.id);
    } else if (group != null) {
      await ref.read(proxiesOverviewNotifierProvider.notifier).changeProxy(group!.tag, server.tag);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flag = server.flag;
    final lead = flag != null
        ? Text(flag, style: const TextStyle(fontSize: 20))
        : CircleAvatar(
            radius: 12,
            backgroundColor: Rocket.accent.withValues(alpha: .15),
            child: Text(
              server.protocolLabel.substring(0, 1),
              style: const TextStyle(fontSize: 12, color: Rocket.accent, fontWeight: FontWeight.w700),
            ),
          );
    return RocketRow(
      leading: _Lead(selected: selected, child: lead),
      title: server.name,
      subtitle: server.detail,
      chevron: false,
      onTap: () => _select(ref),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PingText(ping: ping),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.info_outline_rounded, color: Rocket.accent, size: 22),
            onPressed: () => _showDetails(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _showDetails(BuildContext context, WidgetRef ref) {
    final address = server.host == null ? '—' : '${server.host}${server.port != null ? ':${server.port}' : ''}';
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 92, child: Text(label, style: TextStyle(color: Rocket.muted(context)))),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
    return showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(server.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line('Protocol', server.protocolLabel),
            line('Transport', server.transportLabel),
            line('Address', address),
            line('Profile', profile.name),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialog).pop();
              ref.read(rocketPingsProvider.notifier).test(profile.id, [server]);
            },
            child: const Text('Test'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialog).pop();
              _select(ref);
            },
            child: const Text('Use'),
          ),
        ],
      ),
    );
  }
}

/// Global Routing: Rule (the region's sites go direct) or Proxy (everything through the server),
/// and the region of the rules.
Future<void> showRoutingSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: Rocket.background(context),
  builder: (_) => const _RoutingSheet(),
);

class _RoutingSheet extends ConsumerWidget {
  const _RoutingSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final region = ref.watch(ConfigOptions.region);
    final prefs = ref.watch(sharedPreferencesProvider).requireValue;
    final ruleRegion = region == Region.other ? rocketRuleRegion(prefs) : region;
    const check = Icon(Icons.check_rounded, color: Rocket.accent);

    Future<void> set(Region r) async {
      await saveRocketRuleRegion(prefs, r);
      await ref.read(ConfigOptions.region.notifier).update(r);
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Global Routing',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
            RocketGroup(
              children: [
                RocketRow(
                  icon: Icons.alt_route_rounded,
                  title: 'Rule',
                  subtitle: '${ruleRegion.presentName(t)} sites direct, the rest through the server',
                  trailing: region != Region.other ? check : null,
                  chevron: false,
                  onTap: () => set(ruleRegion),
                ),
                RocketRow(
                  icon: Icons.public_rounded,
                  title: 'Proxy',
                  subtitle: 'Everything through the server',
                  trailing: region == Region.other ? check : null,
                  chevron: false,
                  onTap: () => set(Region.other),
                ),
              ],
            ),
            RocketGroup(
              header: 'Region of the rules',
              children: [
                for (final r in Region.values)
                  if (r != Region.other)
                    RocketRow(
                      title: r.present(t),
                      trailing: r == ruleRegion ? check : null,
                      chevron: false,
                      onTap: () => set(r),
                    ),
              ],
            ),
            RocketGroup(
              children: [
                RocketRow(
                  icon: Icons.tune_rounded,
                  title: t.pages.settings.routing.title,
                  onTap: () {
                    Navigator.of(context).pop();
                    context.goNamed('routingOptions');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
