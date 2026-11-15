import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'mesh.dart';
import 'settings.dart';
import 'store.dart';
import 'strings.dart';

/// Shows today's Jalali and Gregorian dates.
class DateBadge extends StatelessWidget {
  const DateBadge({super.key});

  static const _gMonths = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final j = Jalali.fromDateTime(now);
    final f = j.formatter;
    final jalali = '${f.wN} ${j.day} ${f.mN} ${j.year}';
    final greg = '${now.day} ${_gMonths[now.month - 1]} ${now.year}';
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(colors: [cs.primaryContainer, cs.secondaryContainer]),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(jalali, style: TextStyle(fontWeight: FontWeight.w600, color: cs.onPrimaryContainer)),
          Text(greg, style: TextStyle(color: cs.onSecondaryContainer)),
        ],
      ),
    );
  }
}

void showError(BuildContext context, Object e) {
  final code = e is AppError ? e.code : 'generic';
  var msg = tr('error_$code');
  if (msg == 'error_$code') msg = tr('error_generic');
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

String hhmm(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// Settings sheet: theme, language, logout.
Future<void> showSettingsSheet(BuildContext context, {bool allowLogout = true}) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: ListenableBuilder(
        listenable: settings,
        builder: (_, __) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('theme'), style: Theme.of(ctx).textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.light_mode), label: Text(tr('light'))),
                ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode), label: Text(tr('dark'))),
                ButtonSegment(value: ThemeMode.system, icon: const Icon(Icons.brightness_auto), label: Text(tr('system'))),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (s) => settings.setTheme(s.first),
            ),
            const SizedBox(height: 16),
            Text(tr('language'), style: Theme.of(ctx).textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'fa', label: Text('فارسی')),
                ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {settings.locale.languageCode},
              onSelectionChanged: (s) => settings.setLang(s.first),
            ),
            if (allowLogout) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () {
                  Mesh.i.stop();
                  settings.setSession(null);
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.logout),
                label: Text(tr('logout')),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
