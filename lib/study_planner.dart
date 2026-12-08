import 'dart:math';

class AvailabilitySlot {
  final String id;
  final DateTime start;
  final DateTime end;

  const AvailabilitySlot({
    required this.id,
    required this.start,
    required this.end,
  });

  double get hours =>
      end.isAfter(start) ? end.difference(start).inMinutes / 60.0 : 0.0;
}

class StudyTask {
  final String id;
  final String course;
  final String title;
  final DateTime dueDate;
  final double estimatedHours;

  const StudyTask({
    required this.id,
    required this.course,
    required this.title,
    required this.dueDate,
    required this.estimatedHours,
  });
}

class ScheduledBlock {
  final StudyTask task;
  final DateTime start;
  final DateTime end;
  final double allocatedHours;

  const ScheduledBlock({
    required this.task,
    required this.start,
    required this.end,
    required this.allocatedHours,
  });
}

class StudyPlanResult {
  final List<ScheduledBlock> recommendedTop3;
  final List<StudyTask> deadlineFirstOrder;
  final List<StudyTask> unscheduledTasks;
  final bool usedFallback;
  final String? fallbackReason;
  final double feasibilityRate;
  final double dailyHoursVariance;

  const StudyPlanResult({
    required this.recommendedTop3,
    required this.deadlineFirstOrder,
    required this.unscheduledTasks,
    required this.usedFallback,
    this.fallbackReason,
    required this.feasibilityRate,
    required this.dailyHoursVariance,
  });
}

/// Checks if two time intervals [startA, endA) and [startB, endB) overlap.
bool hasTimeOverlap(DateTime startA, DateTime endA, DateTime startB, DateTime endB) {
  return startA.isBefore(endB) && endA.isAfter(startB);
}

/// Session conflict check used by server/client validation.
bool hasSessionConflict({
  required DateTime newStart,
  required DateTime newEnd,
  required String roomId,
  required List<String> attendeeIds,
  required List<Map<String, dynamic>> existingSessions,
}) {
  if (!newEnd.isAfter(newStart)) return true;

  for (final session in existingSessions) {
    final exStart = session['start'] as DateTime;
    final exEnd = session['end'] as DateTime;
    if (!hasTimeOverlap(newStart, newEnd, exStart, exEnd)) continue;

    final sameRoom = session['room'] == roomId;
    final exAttendees = List<String>.from(session['attendees'] ?? const []);
    final sharedAttendee = attendeeIds.any(exAttendees.contains);

    if (sameRoom || sharedAttendee) {
      return true;
    }
  }
  return false;
}

class StudyPlannerEngine {
  /// Generates up to 3 scheduled blocks using urgency + slack ratio,
  /// with explicit fallback to deadline-first order when availability is insufficient.
  StudyPlanResult generatePlan({
    required List<StudyTask> tasks,
    required List<AvailabilitySlot> availability,
    DateTime? now,
  }) {
    final referenceTime = now ?? DateTime.now();

    final deadlineFirst = List<StudyTask>.from(tasks)
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final validSlots = availability
        .where((s) => s.end.isAfter(s.start) && s.hours > 0)
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final totalAvailableHours =
        validSlots.fold<double>(0.0, (sum, slot) => sum + slot.hours);
    final totalNeededHours = tasks.fold<double>(
        0.0, (sum, task) => sum + max(0.0, task.estimatedHours));

    if (tasks.isEmpty || validSlots.isEmpty || totalAvailableHours <= 0) {
      return StudyPlanResult(
        recommendedTop3: const [],
        deadlineFirstOrder: deadlineFirst,
        unscheduledTasks: deadlineFirst,
        usedFallback: true,
        fallbackReason:
            'Insufficient availability slots or no tasks; showing deadline-first order.',
        feasibilityRate: tasks.isEmpty ? 1.0 : 0.0,
        dailyHoursVariance: 0.0,
      );
    }

    final scoredTasks = List<StudyTask>.from(tasks)
      ..sort((a, b) {
        final scoreA = _priorityScore(a, referenceTime);
        final scoreB = _priorityScore(b, referenceTime);
        if ((scoreB - scoreA).abs() > 1e-6) {
          return scoreB.compareTo(scoreA);
        }
        return a.dueDate.compareTo(b.dueDate);
      });

    final remainingSlotHours = <String, double>{
      for (final slot in validSlots) slot.id: slot.hours,
    };
    final slotCursors = <String, DateTime>{
      for (final slot in validSlots) slot.id: slot.start,
    };
    final dailyTotals = <String, double>{};

    final allBlocks = <ScheduledBlock>[];
    final unscheduled = <StudyTask>[];

    for (final task in scoredTasks) {
      var remainingTaskHours = max(0.25, task.estimatedHours);
      var scheduledAny = false;

      for (final slot in validSlots) {
        if (remainingTaskHours <= 1e-6) break;
        if (!slot.start.isBefore(task.dueDate)) continue;

        final availInSlot = remainingSlotHours[slot.id] ?? 0.0;
        if (availInSlot <= 1e-6) continue;

        final blockStart = slotCursors[slot.id]!;
        final maxUntilDueMinutes = task.dueDate.difference(blockStart).inMinutes;
        if (maxUntilDueMinutes <= 0) continue;

        final maxUntilDueHours = maxUntilDueMinutes / 60.0;
        final allocHours = min(
          remainingTaskHours,
          min(availInSlot, maxUntilDueHours),
        );

        if (allocHours > 1e-6) {
          final minutesToAdd = max(1, (allocHours * 60).round());
          final blockEnd = blockStart.add(Duration(minutes: minutesToAdd));

          allBlocks.add(ScheduledBlock(
            task: task,
            start: blockStart,
            end: blockEnd,
            allocatedHours: allocHours,
          ));

          remainingSlotHours[slot.id] = availInSlot - allocHours;
          slotCursors[slot.id] = blockEnd;
          remainingTaskHours -= allocHours;
          scheduledAny = true;

          final dayKey =
              '${blockStart.year}-${blockStart.month}-${blockStart.day}';
          dailyTotals[dayKey] = (dailyTotals[dayKey] ?? 0.0) + allocHours;
        }
      }

      if (!scheduledAny || remainingTaskHours > 1e-6) {
        unscheduled.add(task);
      }
    }

    final variance = _computeVariance(dailyTotals.values.toList());
    final insufficientCapacity =
        unscheduled.isNotEmpty || totalNeededHours > totalAvailableHours;

    final top3Blocks = <ScheduledBlock>[];
    final seenTaskIds = <String>{};
    for (final block in allBlocks) {
      if (seenTaskIds.add(block.task.id)) {
        top3Blocks.add(block);
        if (top3Blocks.length == 3) break;
      }
    }

    return StudyPlanResult(
      recommendedTop3: insufficientCapacity
          ? deadlineFirst
              .take(3)
              .map((t) => ScheduledBlock(
                    task: t,
                    start: validSlots.first.start,
                    end: validSlots.first.start.add(const Duration(hours: 1)),
                    allocatedHours: min(1.0, t.estimatedHours),
                  ))
              .toList()
          : top3Blocks,
      deadlineFirstOrder: deadlineFirst,
      unscheduledTasks: unscheduled,
      usedFallback: insufficientCapacity,
      fallbackReason: insufficientCapacity
          ? 'Available study hours cannot cover all deadlines without overload; falling back to deadline-first order and flagging unscheduled tasks.'
          : null,
      feasibilityRate: unscheduled.isEmpty ? 1.0 : 0.0,
      dailyHoursVariance: variance,
    );
  }

  double _priorityScore(StudyTask task, DateTime now) {
    final hoursUntilDue = max(1.0, task.dueDate.difference(now).inHours.toDouble());
    final est = max(0.5, task.estimatedHours);
    return (1000.0 / hoursUntilDue) + (est / hoursUntilDue);
  }

  double _computeVariance(List<double> values) {
    if (values.length <= 1) return 0.0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final squaredDiffs =
        values.map((v) => pow(v - mean, 2).toDouble()).toList();
    return squaredDiffs.reduce((a, b) => a + b) / values.length;
  }
}
