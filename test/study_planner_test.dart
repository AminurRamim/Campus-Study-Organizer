import 'package:flutter_test/flutter_test.dart';
import 'package:focusnflow/study_planner.dart';

void main() {
  group('StudyPlannerEngine', () {
    final now = DateTime(2026, 12, 8, 8);
    test('schedules a task inside available time', () {
      final task = StudyTask(id:'a',course:'CS',title:'Assignment',dueDate:now.add(const Duration(days:1)),estimatedHours:2);
      final result = StudyPlannerEngine().generatePlan(tasks:[task],availability:[AvailabilitySlot(id:'s',start:now,end:now.add(const Duration(hours:4)))],now:now);
      expect(result.blocks,hasLength(1));
      expect(result.blocks.first.allocatedHours,2);
      expect(result.feasibilityRate,1);
    });
    test('does not double count overlapping availability slots', () {
      final task = StudyTask(id:'a',course:'CS',title:'Assignment',dueDate:now.add(const Duration(days:1)),estimatedHours:5);
      final result = StudyPlannerEngine().generatePlan(tasks:[task],availability:[
        AvailabilitySlot(id:'s1',start:now,end:now.add(const Duration(hours:3))),
        AvailabilitySlot(id:'s2',start:now.add(const Duration(hours:2)),end:now.add(const Duration(hours:5))),
      ],now:now);
      final total = result.blocks.fold<double>(0,(sum,b)=>sum+b.allocatedHours);
      expect(total,5);
      expect(result.blocks.length,1);
    });
    test('marks tasks that cannot fit as unscheduled without fake blocks', () {
      final task = StudyTask(id:'a',course:'CS',title:'Large task',dueDate:now.add(const Duration(hours:1)),estimatedHours:4);
      final result = StudyPlannerEngine().generatePlan(tasks:[task],availability:[AvailabilitySlot(id:'s',start:now,end:now.add(const Duration(minutes:30)))],now:now);
      expect(result.usedFallback,true);
      expect(result.unscheduledTasks,contains(task));
      expect(result.blocks,hasLength(1));
      expect(result.feasibilityRate,0);
    });
    test('recommended top three contains distinct tasks', () {
      final tasks = [
        StudyTask(id:'a',course:'CS',title:'A',dueDate:now.add(const Duration(days:1)),estimatedHours:4),
        StudyTask(id:'b',course:'CS',title:'B',dueDate:now.add(const Duration(days:2)),estimatedHours:1),
      ];
      final result = StudyPlannerEngine().generatePlan(tasks:tasks,availability:[
        AvailabilitySlot(id:'s',start:now,end:now.add(const Duration(hours:8))),
      ],now:now);
      expect(result.recommendedTop3.map((b)=>b.task.id).toSet().length,result.recommendedTop3.length);
    });
    test('detects room and attendee conflicts but permits adjacent sessions', () {
      final existing=[{'start':now,'end':now.add(const Duration(hours:1)),'roomId':'R1','attendeeIds':['u1']}];
      expect(hasSessionConflict(newStart:now.add(const Duration(minutes:30)),newEnd:now.add(const Duration(hours:2)),roomId:'R2',attendeeIds:['u2'],existingSessions:existing),false);
      expect(hasSessionConflict(newStart:now.add(const Duration(minutes:30)),newEnd:now.add(const Duration(hours:2)),roomId:'R1',attendeeIds:['u2'],existingSessions:existing),true);
      expect(hasSessionConflict(newStart:now.add(const Duration(hours:1)),newEnd:now.add(const Duration(hours:2)),roomId:'R1',attendeeIds:['u1'],existingSessions:existing),false);
    });
  });
}
