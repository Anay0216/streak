import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/widgets/health_steps_widgets.dart';

void main() {
  group('HealthMetric & openGym integration', () {
    test('Habit serializes and restores healthMetric', () {
      final habit = Habit(
        id: 'gym-1',
        name: 'Gym Workout',
        color: Colors.purple,
        order: 0,
        kind: HabitKind.positive,
        healthMetric: HealthMetric.openGymWorkouts,
      );

      final restored = Habit.fromMap(habit.toMap());
      expect(restored.healthMetric, HealthMetric.openGymWorkouts);
      expect(restored.effectiveHealthMetric, HealthMetric.openGymWorkouts);
      expect(restored.readsHealth, isTrue);
      expect(restored.readsSteps, isFalse);
      expect(restored.effectiveHealthMetric!.isOpenGym, isTrue);
      expect(restored.effectiveHealthMetric!.isWorkout, isTrue);
    });

    test('Legacy healthSteps=true maps to HealthMetric.steps', () {
      final legacy = Habit(
        id: 'steps-1',
        name: 'Daily Steps',
        color: Colors.blue,
        order: 1,
        kind: HabitKind.quantitative,
        healthSteps: true,
      );

      expect(legacy.healthMetric, isNull);
      expect(legacy.effectiveHealthMetric, HealthMetric.steps);
      expect(legacy.readsSteps, isTrue);
      expect(legacy.readsHealth, isTrue);

      final restored = Habit.fromMap(legacy.toMap());
      expect(restored.effectiveHealthMetric, HealthMetric.steps);
      expect(restored.readsSteps, isTrue);
    });

    test('copyWith clears healthMetric when clearHealthMetric is true', () {
      final habit = Habit(
        id: 'kcal-1',
        name: 'Burn Calories',
        color: Colors.orange,
        order: 2,
        kind: HabitKind.quantitative,
        healthMetric: HealthMetric.activeCalories,
      );

      final cleared = habit.copyWith(clearHealthMetric: true);
      expect(cleared.healthMetric, isNull);
      expect(cleared.effectiveHealthMetric, isNull);
      expect(cleared.readsHealth, isFalse);
    });

    test('healthMetricLabel returns readable labels for all metrics', () {
      expect(healthMetricLabel(null), 'Off');
      expect(healthMetricLabel(HealthMetric.openGymWorkouts), 'openGym Workouts');
      expect(healthMetricLabel(HealthMetric.openGymMinutes), 'openGym Minutes');
      expect(healthMetricLabel(HealthMetric.workouts), 'Any Workout');
      expect(healthMetricLabel(HealthMetric.workoutMinutes), 'Workout Minutes');
      expect(healthMetricLabel(HealthMetric.steps), 'Steps');
      expect(healthMetricLabel(HealthMetric.activeCalories), 'Active Calories');
      expect(healthMetricLabel(HealthMetric.sleepMinutes), 'Sleep (min)');
      expect(healthMetricLabel(HealthMetric.weight), 'Weight (kg)');
    });
  });
}
