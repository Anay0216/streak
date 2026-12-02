import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';

enum HealthAccess { unsupported, denied, granted }

class HealthSteps {
  const HealthSteps._();

  static const _channel = MethodChannel('streak/health');
  static const _days = 7;
  static Future<void>? _running;

  static Future<HealthAccess> access([
    HealthMetric metric = HealthMetric.steps,
  ]) async {
    if (!Platform.isAndroid) return HealthAccess.unsupported;
    try {
      final status = await _channel.invokeMethod<String>(
        'status',
        {'metric': metric.name},
      );
      return HealthAccess.values.asNameMap()[status] ??
          HealthAccess.unsupported;
    } on PlatformException {
      return HealthAccess.unsupported;
    } on MissingPluginException {
      return HealthAccess.unsupported;
    }
  }

  static Future<bool> request([
    HealthMetric metric = HealthMetric.steps,
  ]) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'request',
            {'metric': metric.name},
          ) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> isOpenGymInstalled() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isOpenGymInstalled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> openOpenGym() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('openOpenGym') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> sync(HabitsController habits) =>
      _running ??= _sync(habits).whenComplete(() => _running = null);

  static Future<void> _sync(HabitsController habits) async {
    final linked = habits.habits.where((h) => h.readsHealth).toList();
    if (linked.isEmpty) return;

    final today = AppClock.today();
    final days = [for (var i = _days - 1; i >= 0; i--) today.addDays(-i)];
    final now = DateTime.now().millisecondsSinceEpoch;
    final ranges = [
      for (final day in days)
        [
          _start(day),
          math.max(_start(day) + 1, math.min(_start(day.addDays(1)), now)),
        ],
    ];

    final byMetric = <HealthMetric, List<Habit>>{};
    for (final habit in linked) {
      final metric = habit.effectiveHealthMetric;
      if (metric != null) {
        (byMetric[metric] ??= []).add(habit);
      }
    }

    for (final entry in byMetric.entries) {
      final metric = entry.key;
      if (await access(metric) != HealthAccess.granted) continue;

      List<double>? values;
      try {
        final raw = await _channel.invokeListMethod<num>(
          metric == HealthMetric.steps ? 'readSteps' : 'readMetric',
          {
            'metric': metric.name,
            'ranges': ranges,
          },
        );
        values = raw?.map((n) => n.toDouble()).toList();
      } on PlatformException {
        continue;
      } on MissingPluginException {
        continue;
      }

      if (values == null || values.length != days.length) continue;

      for (final habit in entry.value) {
        final floor = habit.createdAt.atMidnight;
        await habits.logHealth(habit.id, {
          for (var i = 0; i < days.length; i++)
            if (values[i] > 0 && !days[i].isBefore(floor))
              days[i]: habit.kind == HabitKind.positive ? 1.0 : values[i],
        });
      }
    }
  }

  static int _start(DateTime day) =>
      DateTime(day.year, day.month, day.day, AppClock.cutoffHour)
          .millisecondsSinceEpoch;
}
