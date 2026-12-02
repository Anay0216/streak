import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/pages/health_info_page.dart';
import 'package:streak/services/health_steps.dart';

String healthMetricLabel(HealthMetric? metric) => switch (metric) {
      null => 'Off',
      HealthMetric.openGymWorkouts => 'openGym Workouts',
      HealthMetric.openGymMinutes => 'openGym Minutes',
      HealthMetric.workouts => 'Any Workout',
      HealthMetric.workoutMinutes => 'Workout Minutes',
      HealthMetric.steps => 'Steps',
      HealthMetric.activeCalories => 'Active Calories',
      HealthMetric.sleepMinutes => 'Sleep (min)',
      HealthMetric.weight => 'Weight (kg)',
    };

IconData healthMetricIcon(HealthMetric? metric) => switch (metric) {
      null => LucideIcons.activity,
      HealthMetric.openGymWorkouts ||
      HealthMetric.openGymMinutes ||
      HealthMetric.workouts ||
      HealthMetric.workoutMinutes =>
        LucideIcons.dumbbell,
      HealthMetric.steps => LucideIcons.footprints,
      HealthMetric.activeCalories => LucideIcons.flame,
      HealthMetric.sleepMinutes => LucideIcons.moon,
      HealthMetric.weight => LucideIcons.scale,
    };

class HealthStepsBadge extends StatelessWidget {
  const HealthStepsBadge({
    super.key,
    required this.color,
    this.metric,
  });

  final Color color;
  final HealthMetric? metric;

  @override
  Widget build(BuildContext context) {
    final label = metric?.isOpenGym == true ? 'openGym · Health' : 'Health Connect';
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: () => AppNavigator.push(const HealthInfoPage()),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(healthMetricIcon(metric), size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HealthMetricField extends StatelessWidget {
  const HealthMetricField({
    super.key,
    required this.metric,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final HealthMetric? metric;
  final Color color;
  final ValueChanged<HealthMetric?> onChanged;
  final bool compact;

  Future<void> _pick(BuildContext context) async {
    final selected = await showModalBottomSheet<HealthMetric?>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = sheetContext.colors;
        final options = <HealthMetric?>[
          null,
          HealthMetric.openGymWorkouts,
          HealthMetric.openGymMinutes,
          HealthMetric.workouts,
          HealthMetric.workoutMinutes,
          HealthMetric.steps,
          HealthMetric.activeCalories,
          HealthMetric.sleepMinutes,
          HealthMetric.weight,
        ];
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              Text(
                'Health Connect & openGym',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Auto-log this habit on-device from Health Connect or openGym workouts.',
                style: TextStyle(
                  fontSize: 13,
                  color: sheetContext.tokens.muted,
                ),
              ),
              const SizedBox(height: 12),
              for (final option in options)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Icon(
                    healthMetricIcon(option),
                    color: option == metric ? color : sheetContext.tokens.muted,
                  ),
                  title: Text(
                    healthMetricLabel(option),
                    style: TextStyle(
                      fontWeight:
                          option == metric ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  trailing: option == metric
                      ? Icon(LucideIcons.check, color: color, size: 18)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(option),
                ),
            ],
          ),
        );
      },
    );
    if (!context.mounted) return;
    if (selected == metric) return;
    if (selected != null) {
      final access = await HealthSteps.access(selected);
      if (access == HealthAccess.denied) {
        final granted = await HealthSteps.request(selected);
        if (!granted && context.mounted) {
          AppSnackbar.action(
            context,
            context.l10n.health_steps_denied,
            label: context.l10n.health_permission,
            onPressed: HealthSteps.openSettings,
          );
        }
      }
    }
    onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _pick(context),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 14,
          vertical: compact ? 10 : 12,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: metric != null
              ? Border.all(color: color.withValues(alpha: 0.4))
              : null,
        ),
        child: Row(
          children: [
            Icon(
              healthMetricIcon(metric),
              size: 18,
              color: metric != null ? color : context.tokens.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Health Connect / openGym',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    healthMetricLabel(metric),
                    style: TextStyle(
                      fontSize: 12,
                      color: metric != null ? color : context.tokens.muted,
                      fontWeight:
                          metric != null ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: context.tokens.muted,
            ),
          ],
        ),
      ),
    );
  }
}
