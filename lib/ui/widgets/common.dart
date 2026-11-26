import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/repo.dart';

class OfflineChip extends StatelessWidget {
  const OfflineChip({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFF0A5E4E);
    return Tooltip(
      message: 'Semua data tersimpan di perangkat ini. Tidak butuh internet.',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFE3F2EE), borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 16, color: fg),
            if (!compact) ...[
              const SizedBox(width: 6),
              const Text('Offline · data di perangkat',
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.icon, this.valueColor});
  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              if (icon != null) ...[Icon(icon, size: 18, color: Colors.black54), const SizedBox(width: 6)],
              Flexible(child: Text(label, style: t.bodyMedium?.copyWith(color: Colors.black54))),
            ]),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: valueColor ?? inkColor)),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing, this.padding = true});
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(children: [
              Expanded(
                child: Text(title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ?trailing,
            ]),
          ),
          const Divider(),
          if (padding) Padding(padding: const EdgeInsets.all(16), child: child) else child,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: Colors.black38),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
        ]),
      ),
    );
  }
}

/// Soft colored tile per category, picked from a fixed palette.
(Color, Color) tintFor(String key) {
  const palette = [
    (Color(0xFFDDEFF5), Color(0xFF1F5F75)),
    (Color(0xFFFCEBD9), Color(0xFF8A4B12)),
    (Color(0xFFEEE7F6), Color(0xFF5B3E85)),
    (Color(0xFFE3F2EE), Color(0xFF0A5E4E)),
    (Color(0xFFFBE4E6), Color(0xFF8E2A36)),
    (Color(0xFFF2F0DA), Color(0xFF5E5714)),
  ];
  final h = key.toLowerCase().codeUnits.fold<int>(0, (a, b) => a + b);
  return palette[h % palette.length];
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Runs an action and shows a friendly message for [UserError]s.
Future<bool> runGuarded(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
    return true;
  } on UserError catch (e) {
    if (context.mounted) showSnack(context, e.message);
  } catch (e) {
    if (context.mounted) showSnack(context, 'Terjadi kesalahan: $e');
  }
  return false;
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String ok = 'Ya, lanjut', bool danger = false}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: warnColor) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Standard header row inside sheets/dialogs.
class SheetHeader extends StatelessWidget {
  const SheetHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
      ),
      ?trailing,
    ]);
  }
}
