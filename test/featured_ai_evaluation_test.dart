import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnflow/study_planner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Featured AI Logic evaluates the fixed 20-scenario dataset', () async {
    final raw = await rootBundle.loadString('assets/evaluation/scenarios.json');
    final scenarios = jsonDecode(raw) as List;
    expect(scenarios.length, 20);
    var heuristicFeasible = 0, baselineFeasible = 0;
    var heuristicVarianceTotal = 0.0, baselineVarianceTotal = 0.0;
    for (final item in scenarios) {
      final now = DateTime.parse(item['now'] as String);
      final tasks = (item['tasks'] as List).map((t) => StudyTask(
        id: t['id'] as String, course: t['course'] as String, title: t['title'] as String,
        dueDate: now.add(Duration(hours: (t['dueHours'] as num?)?.toInt() ?? 48)),
        estimatedHours: (t['estimatedHours'] as num?)?.toDouble() ?? 0,
        difficulty: (t['difficulty'] as num).toInt(),
      )).toList();
      final slots = (item['availability'] as List).map((a) => AvailabilitySlot(
        id: '${item['id']}_${a['startHours']}', start: now.add(Duration(hours: (a['startHours'] as num).toInt())),
        end: now.add(Duration(hours: (a['endHours'] as num).toInt())),
      )).toList();
      final engine = StudyPlannerEngine();
      final heuristic = engine.generatePlan(tasks: tasks, availability: slots, now: now);
      final baseline = engine.generatePlan(tasks: tasks, availability: slots, now: now, deadlineFirstBaseline: true);
      if (heuristic.feasibilityRate >= 0.999) heuristicFeasible++;
      if (baseline.feasibilityRate >= 0.999) baselineFeasible++;
      heuristicVarianceTotal += heuristic.dailyHoursVariance;
      baselineVarianceTotal += baseline.dailyHoursVariance;
    }
    // Metrics are deliberately measured, not asserted to outperform the baseline.
    // The stable scenario count guards against accidentally shrinking the evaluation set.
    expect(heuristicFeasible, inInclusiveRange(0, 20));
    expect(baselineFeasible, inInclusiveRange(0, 20));
    // ignore: avoid_print
    print('20 scenarios: heuristic fully-feasible=$heuristicFeasible/20; deadline-first fully-feasible=$baselineFeasible/20');
    print('Mean daily-hours variance: heuristic=${(heuristicVarianceTotal / 20).toStringAsFixed(3)}; deadline-first=${(baselineVarianceTotal / 20).toStringAsFixed(3)}');
  });
}
