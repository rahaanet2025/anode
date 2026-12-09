import 'package:material_ui/material_ui.dart';

/// The look of Parvaz's pages: grouped rounded cards on a plain background, as iOS settings and
/// Shadowrocket lay them out.
abstract class Rocket {
  static const accent = Color(0xFF0A84FF);
  static const good = Color(0xFF30D158);
  static const fair = Color(0xFFFF9F0A);
  static const bad = Color(0xFFFF453A);
  static const radius = 14.0;
  static const maxWidth = 680.0;

  static bool _dark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) => _dark(context) ? Colors.black : const Color(0xFFF2F2F7);

  static Color card(BuildContext context) => _dark(context) ? const Color(0xFF1C1C1E) : Colors.white;

  static Color muted(BuildContext context) => _dark(context) ? const Color(0xFF8E8E93) : const Color(0xFF6C6C70);

  static Color divider(BuildContext context) => _dark(context) ? const Color(0xFF38383A) : const Color(0xFFD1D1D6);

  /// The colour of a ping: green when fast, orange when slow, red when it timed out.
  static Color ping(int ms) => ms <= 0
      ? bad
      : ms < 300
      ? good
      : ms < 800
      ? fair
      : bad;
}

/// A page of rounded groups, centred and no wider than [Rocket.maxWidth].
class RocketPage extends StatelessWidget {
  const RocketPage({super.key, required this.title, required this.children, this.leading, this.actions});

  final String title;
  final List<Widget> children;
  final Widget? leading;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final background = Rocket.background(context);
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: leading,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        actions: actions,
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Rocket.maxWidth),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: children),
        ),
      ),
    );
  }
}

/// Rows in one rounded card, with hairlines between them, a header above and a note below.
class RocketGroup extends StatelessWidget {
  const RocketGroup({super.key, required this.children, this.header, this.footer, this.headerTrailing});

  final List<Widget> children;
  final String? header;
  final Widget? headerTrailing;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final muted = Rocket.muted(context);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 0.5, thickness: 0.5, indent: 52, color: Rocket.divider(context)));
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null || headerTrailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      header ?? '',
                      style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (headerTrailing != null) headerTrailing!,
                ],
              ),
            ),
          Material(
            color: Rocket.card(context),
            borderRadius: BorderRadius.circular(Rocket.radius),
            clipBehavior: Clip.antiAlias,
            child: Column(children: rows),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(footer!, style: TextStyle(color: muted, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

/// One row of a [RocketGroup]: an icon, a title with an optional subtitle, and a value, a widget
/// or a chevron at the end.
class RocketRow extends StatelessWidget {
  const RocketRow({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.iconColor,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.chevron,
  });

  final String title;
  final IconData? icon;
  final Widget? leading;
  final Color? iconColor;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Shown when there is a tap and no trailing widget, unless false.
  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    final muted = Rocket.muted(context);
    final showChevron = chevron ?? (onTap != null && trailing == null);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: leading ?? (icon != null ? Icon(icon, size: 22, color: iconColor ?? Rocket.accent) : null),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 11.5),
                      ),
                  ],
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(value!, style: TextStyle(color: muted, fontSize: 15)),
                ),
              if (trailing != null) Padding(padding: const EdgeInsets.only(left: 8), child: trailing),
              if (showChevron) Icon(Icons.chevron_right_rounded, color: muted, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tile of the dashboard: a label with its icon over one or two lines of numbers.
class RocketTile extends StatelessWidget {
  const RocketTile({super.key, required this.icon, required this.label, required this.lines, this.onTap});

  final IconData icon;
  final String label;
  final List<String> lines;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Rocket.muted(context);
    return Material(
      color: Rocket.card(context),
      borderRadius: BorderRadius.circular(Rocket.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 13)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final line in lines)
                Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}
