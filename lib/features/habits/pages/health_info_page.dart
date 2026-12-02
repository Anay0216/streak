import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/habits/widgets/health_steps_widgets.dart';
import 'package:streak/services/health_steps.dart';

class HealthInfoPage extends StatefulWidget {
  const HealthInfoPage({super.key});

  @override
  State<HealthInfoPage> createState() => _HealthInfoPageState();
}

class _HealthInfoPageState extends State<HealthInfoPage> {
  bool _openGymInstalled = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    HealthSteps.isOpenGymInstalled().then((installed) {
      if (mounted) setState(() => _openGymInstalled = installed);
    });
  }

  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      await HealthSteps.sync(context.read<HabitsController>());
      if (mounted) {
        AppSnackbar.success(context, 'Health Connect synced');
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final linked = context
        .watch<HabitsController>()
        .habits
        .where((h) => h.readsHealth)
        .toList();
    final points = [
      (LucideIcons.footprints, context.l10n.health_point_read),
      (
        LucideIcons.dumbbell,
        'Syncs openGym workouts, exercise minutes, active calories, sleep, and body weight from Health Connect.',
      ),
      (LucideIcons.smartphone, context.l10n.health_point_local),
      (LucideIcons.toggleLeft, context.l10n.health_point_off),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => AppNavigator.pop(),
        ),
        title: const Text('Health Connect & openGym'),
      ),
      body: ListView(
        padding: context.pagePadding(20, 12, 20, 24),
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.activity, size: 32, color: scheme.primary),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            context.l10n.health_intro,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 24),
          for (final (icon, text) in points)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: context.tokens.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (linked.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Linked Habits (${linked.length})',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            for (final h in linked)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      healthMetricIcon(h.effectiveHealthMetric),
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        h.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      healthMetricLabel(h.effectiveHealthMetric),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _syncing ? null : _syncNow,
            icon: Icon(
              _syncing ? LucideIcons.loader : LucideIcons.refreshCw,
              size: 18,
            ),
            label: Text(_syncing ? 'Syncing...' : 'Sync Health Connect now'),
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: HealthSteps.openSettings,
            icon: const Icon(LucideIcons.shieldCheck, size: 18),
            label: Text(context.l10n.health_manage),
          ),
          if (_openGymInstalled) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: HealthSteps.openOpenGym,
              icon: const Icon(LucideIcons.dumbbell, size: 18),
              label: const Text('Open openGym'),
            ),
          ],
        ],
      ),
    );
  }
}
