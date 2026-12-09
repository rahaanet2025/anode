import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/failures.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/features/profile/overview/profiles_notifier.dart';
import 'package:hiddify/features/profile/overview/profiles_update_dialog.dart';
import 'package:hiddify/features/profile/widget/profile_tile.dart';
import 'package:hiddify/features/rocket/rocket_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Config: where subscriptions and configs come in and are kept, and the rules they run with.
class RocketConfigPage extends ConsumerWidget {
  const RocketConfigPage({super.key});

  Future<void> _removeInactive(WidgetRef ref) async {
    final notifier = ref.read(profilesNotifierProvider.notifier);
    final inactive = await notifier.findInactive();
    if (inactive.isEmpty) {
      final t = ref.read(translationsProvider).requireValue;
      ref.read(inAppNotificationControllerProvider).showInfoToast(t.pages.profiles.removeInactive.none);
      return;
    }
    final ids = await ref.read(dialogNotifierProvider.notifier).showRemoveInactiveProfiles(inactive);
    if (ids == null || ids.isEmpty) return;
    await notifier.deleteProfiles([
      for (final item in inactive)
        if (ids.contains(item.profile.id)) item.profile,
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final profiles = ref.watch(profilesNotifierProvider);
    final sheets = ref.read(bottomSheetsNotifierProvider.notifier);

    return RocketPage(
      title: 'Config',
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
      children: [
        RocketGroup(
          children: [
            RocketRow(
              icon: Icons.download_rounded,
              title: 'Import…',
              subtitle: 'Link, QR code, file, clipboard, or Wi-Fi from a computer',
              onTap: () => sheets.showAddProfile(),
            ),
            RocketRow(
              icon: Icons.sync_rounded,
              title: t.pages.profiles.updateSubscriptions,
              onTap: () => startProfilesUpdate(ref),
            ),
            RocketRow(
              icon: Icons.delete_sweep_outlined,
              title: t.pages.profiles.removeInactive.action,
              onTap: () => _removeInactive(ref),
            ),
            RocketRow(
              icon: Icons.sort_rounded,
              title: t.common.sort,
              onTap: () => ref.read(dialogNotifierProvider.notifier).showSortProfiles(),
            ),
          ],
        ),
        RocketGroup(
          header: 'Rules',
          children: [
            RocketRow(
              icon: Icons.alt_route_rounded,
              title: t.pages.settings.routing.title,
              subtitle: 'Region, apps, domains and IPs: direct, proxy or block',
              onTap: () => context.goNamed('routingOptions'),
            ),
            RocketRow(
              icon: Icons.dns_outlined,
              title: t.pages.settings.dns.title,
              onTap: () => context.goNamed('dnsOptions'),
            ),
            RocketRow(
              icon: Icons.content_cut_rounded,
              title: t.pages.settings.tlsTricks.title,
              subtitle: 'Fragment, padding, mixed SNI case',
              onTap: () => context.goNamed('tlsTricks'),
            ),
            RocketRow(
              icon: Icons.link_rounded,
              title: 'Chain',
              subtitle: 'Extra security and unblocker hops: WARP, Psiphon, another profile',
              onTap: () => context.goNamed('chainOptions'),
            ),
            RocketRow(
              icon: Icons.auto_mode_rounded,
              title: 'Auto select',
              subtitle: 'Lowest ping, balance, keep the fastest few',
              onTap: () => context.goNamed('autoSelect'),
            ),
          ],
        ),
        ...switch (profiles) {
          AsyncData(:final value) when value.isNotEmpty => [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(
                'Subscriptions and configs',
                style: TextStyle(color: Rocket.muted(context), fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            for (final profile in value)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ProfileTile(key: ValueKey(profile.id), profile: profile),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Text(
                'The outlined one is in use. Tap another to use it; its menu updates, shares, edits or deletes it.',
                style: TextStyle(color: Rocket.muted(context), fontSize: 12),
              ),
            ),
          ],
          AsyncData() => [
            RocketGroup(
              children: [
                RocketRow(
                  icon: Icons.add_circle_outline_rounded,
                  title: 'Add a subscription',
                  onTap: () => sheets.showAddProfile(),
                ),
              ],
            ),
          ],
          AsyncError(:final error) => [Text(t.presentShortError(error))],
          _ => [const Center(child: CircularProgressIndicator())],
        },
      ],
    );
  }
}
