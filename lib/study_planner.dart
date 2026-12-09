import 'dart:math';

class AvailabilitySlot {
  const AvailabilitySlot({required this.id, required this.start, required this.end});
  final String id;
  final DateTime start;
  final DateTime end;
  double get hours => end.isAfter(start) ? end.difference(start).inMinutes / 60 : 0;
}

class StudyTask {
  const StudyTask({required this.id, required this.course, required this.title,
    required this.dueDate, required this.estimatedHours, this.difficulty = 3});
  final String id, course, title;
  final DateTime dueDate;
  final double estimatedHours;
  final int difficulty;
}

class ScheduledBlock {
  const ScheduledBlock({required this.task, required this.start, required this.end, required this.allocatedHours});
  final StudyTask task;
  final DateTime start, end;
  final double allocatedHours;
}

class StudyPlanResult {
  const StudyPlanResult({required this.blocks, required this.deadlineFirstOrder,
    required this.unscheduledTasks, required this.feasibilityRate,
    required this.dailyHoursVariance, required this.usedFallback, this.fallbackReason});
  final List<ScheduledBlock> blocks;
  final List<StudyTask> deadlineFirstOrder, unscheduledTasks;
  final double feasibilityRate, dailyHoursVariance;
  final bool usedFallback;
  final String? fallbackReason;
  List<ScheduledBlock> get recommendedTop3 {
    final seen = <String>{};
    return blocks.where((block) => seen.add(block.task.id)).take(3).toList();
  }
}

bool hasTimeOverlap(DateTime aStart, DateTime aEnd, DateTime bStart, DateTime bEnd) =>
    aStart.isBefore(bEnd) && aEnd.isAfter(bStart);

bool hasSessionConflict({required DateTime newStart, required DateTime newEnd,
  required String roomId, required List<String> attendeeIds,
  required List<Map<String, dynamic>> existingSessions}) {
  if (!newEnd.isAfter(newStart)) return true;
  for (final session in existingSessions) {
    final start = session['start']; final end = session['end'];
    if (start is! DateTime || end is! DateTime || !end.isAfter(start)) continue;
    if (!hasTimeOverlap(newStart, newEnd, start, end)) continue;
    final sameRoom = session['roomId'] == roomId;
    final members = (session['attendeeIds'] as List?)?.whereType<String>().toSet() ?? <String>{};
    if (sameRoom || attendeeIds.any(members.contains)) return true;
  }
  return false;
}

/// Deterministic, explainable heuristic. Availability is normalized to prevent
/// overlapping input slots from being counted or scheduled twice.
class StudyPlannerEngine {
  StudyPlanResult generatePlan({required List<StudyTask> tasks,
    required List<AvailabilitySlot> availability, DateTime? now, bool deadlineFirstBaseline = false}) {
    final reference = now ?? DateTime.now();
    final deadlineFirst = [...tasks]..sort((a,b) => a.dueDate.compareTo(b.dueDate));
    final validTasks = tasks.where((t) => t.id.isNotEmpty && t.title.trim().isNotEmpty &&
      t.estimatedHours.isFinite && t.estimatedHours > 0 && t.difficulty >= 1 && t.difficulty <= 5 && t.dueDate.isAfter(reference)).toList();
    final slots = _normalizeSlots(availability.where((s) => s.id.isNotEmpty && s.end.isAfter(s.start) && s.end.isAfter(reference)).toList(), reference);
    if (validTasks.isEmpty || slots.isEmpty) {
      return StudyPlanResult(blocks: const [], deadlineFirstOrder: deadlineFirst,
        unscheduledTasks: deadlineFirst, feasibilityRate: tasks.isEmpty ? 1 : 0,
        dailyHoursVariance: 0, usedFallback: true,
        fallbackReason: 'No valid future tasks or availability. Review inputs and use deadline-first order.');
    }
    final ordered = [...validTasks]..sort((a,b) {
      if (deadlineFirstBaseline) return a.dueDate.compareTo(b.dueDate);
      final score = _score(b, reference).compareTo(_score(a, reference));
      return score != 0 ? score : a.dueDate.compareTo(b.dueDate);
    });
    final blocks = <ScheduledBlock>[];
    final unscheduled = <StudyTask>[];
    final dayHours = <String,double>{};
    final cursors = slots.map((s) => s.start).toList();
    final remaining = slots.map((s) => s.hours).toList();

    for (final task in ordered) {
      var needed = task.estimatedHours;
      for (var i=0; i<slots.length && needed > 0.001; i++) {
        final start = cursors[i].isBefore(reference) ? reference : cursors[i];
        if (!start.isBefore(task.dueDate) || remaining[i] <= 0.001) continue;
        final minutesBeforeDeadline = task.dueDate.difference(start).inMinutes;
        final availableMinutes = min((remaining[i]*60).floor(), minutesBeforeDeadline);
        if (availableMinutes <= 0) continue;
        final minutes = min((needed*60).ceil(), availableMinutes);
        if (minutes <= 0) continue;
        final end = start.add(Duration(minutes: minutes));
        final hours = minutes/60;
        blocks.add(ScheduledBlock(task: task, start: start, end: end, allocatedHours: hours));
        cursors[i] = end;
        remaining[i] -= hours;
        needed -= hours;
        final key = '${start.year}-${start.month}-${start.day}';
        dayHours[key] = (dayHours[key] ?? 0) + hours;
      }
      if (needed > 0.01) unscheduled.add(task);
    }
    final scheduledTaskIds = blocks.map((b) => b.task.id).toSet();
    final validCount = validTasks.length;
    final completedCount = validTasks.where((t) => scheduledTaskIds.contains(t.id) && !unscheduled.contains(t)).length;
    final variance = _variance(dayHours.values.toList());
    return StudyPlanResult(blocks: blocks, deadlineFirstOrder: deadlineFirst,
      unscheduledTasks: [...unscheduled, ...tasks.where((t) => !validTasks.contains(t))],
      feasibilityRate: validCount == 0 ? 0 : completedCount/validCount,
      dailyHoursVariance: variance, usedFallback: unscheduled.isNotEmpty,
      fallbackReason: unscheduled.isEmpty ? null : '${unscheduled.length} task(s) could not fit before their deadlines. No overlapping placeholder blocks were generated.');
  }

  double _score(StudyTask task, DateTime now) {
    final hoursLeft = max(1, task.dueDate.difference(now).inMinutes/60);
    return (1/hoursLeft) * (1 + task.difficulty*0.15 + min(task.estimatedHours, 8)*0.08);
  }

  List<AvailabilitySlot> _normalizeSlots(List<AvailabilitySlot> input, DateTime now) {
    input.sort((a,b) => a.start.compareTo(b.start));
    final result = <AvailabilitySlot>[];
    for (final slot in input) {
      final start = slot.start.isBefore(now) ? now : slot.start;
      if (!slot.end.isAfter(start)) continue;
      if (result.isEmpty || !start.isBefore(result.last.end)) {
        result.add(AvailabilitySlot(id: slot.id, start: start, end: slot.end));
      } else if (slot.end.isAfter(result.last.end)) {
        final previous = result.removeLast();
        result.add(AvailabilitySlot(id: previous.id, start: previous.start, end: slot.end));
      }
    }
    return result;
  }
  double _variance(List<double> values) {
    if (values.length < 2) return 0;
    final mean = values.reduce((a,b) => a+b)/values.length;
    return values.map((v) => pow(v-mean,2).toDouble()).reduce((a,b) => a+b)/values.length;
  }
}
