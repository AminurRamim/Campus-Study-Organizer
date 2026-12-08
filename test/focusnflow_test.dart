import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_study_organizer/study_planner.dart';
import 'package:campus_study_organizer/room_discovery_screen.dart';

void main() {
  group('Session Conflict Detection', () {
    test('detects overlapping room booking', () {
      final now = DateTime(2026, 12, 9, 10, 0);
      final existing = [
        {
          'start': now.add(const Duration(hours: 1)),
          'end': now.add(const Duration(hours: 2)),
          'room': 'LIB-204',
          'attendees': ['u1'],
        }
      ];

      final conflict = hasSessionConflict(
        newStart: now.add(const Duration(hours: 1, minutes: 30)),
        newEnd: now.add(const Duration(hours: 2, minutes: 30)),
        roomId: 'LIB-204',
        attendeeIds: ['u2'],
        existingSessions: existing,
      );

      expect(conflict, isTrue);
    });

    test('allows adjacent non-overlapping session', () {
      final now = DateTime(2026, 12, 9, 10, 0);
      final existing = [
        {
          'start': now.add(const Duration(hours: 1)),
          'end': now.add(const Duration(hours: 2)),
          'room': 'LIB-204',
          'attendees': ['u1'],
        }
      ];

      final conflict = hasSessionConflict(
        newStart: now.add(const Duration(hours: 2)),
        newEnd: now.add(const Duration(hours: 3)),
        roomId: 'LIB-204',
        attendeeIds: ['u2'],
        existingSessions: existing,
      );

      expect(conflict, isFalse);
    });
  });

  group('Featured AI Study Planner', () {
    test('triggers fallback and flags unscheduled tasks when overloaded', () {
      final now = DateTime(2026, 12, 9, 9, 0);
      final engine = StudyPlannerEngine();

      final result = engine.generatePlan(
        now: now,
        tasks: [
          StudyTask(
            id: 't1',
            course: 'CSC 4360',
            title: 'Final APK & Demo',
            dueDate: now.add(const Duration(days: 4)),
            estimatedHours: 6.0,
          ),
          StudyTask(
            id: 't2',
            course: 'MATH 2210',
            title: 'Problem Set 9',
            dueDate: now.add(const Duration(days: 2)),
            estimatedHours: 4.0,
          ),
        ],
        availability: [
          AvailabilitySlot(
            id: 's1',
            start: now.add(const Duration(hours: 2)),
            end: now.add(const Duration(hours: 3)),
          ),
        ],
      );

      expect(result.usedFallback, isTrue);
      expect(result.unscheduledTasks, isNotEmpty);
      expect(result.deadlineFirstOrder.first.id, 't2');
    });
  });

  group('Room Discovery Widget', () {
    testWidgets('renders stale, unknown, and empty filter states', (tester) async {
      final now = DateTime(2026, 12, 9, 14, 0);
      final rooms = [
        StudyRoom(
          id: 'r1',
          name: 'Room A',
          capacity: 6,
          currentOccupancy: 2,
          amenities: ['Whiteboard'],
          updatedAt: now.subtract(const Duration(minutes: 30)),
        ),
        StudyRoom(
          id: 'r2',
          name: 'Room B',
          capacity: 8,
          currentOccupancy: -1,
          amenities: ['Projector'],
          updatedAt: null,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RoomDiscoveryView(
              isLoading: false,
              rooms: rooms,
              minCapacity: 6,
              now: now,
            ),
          ),
        ),
      );

      expect(find.textContaining('Stale occupancy'), findsOneWidget);
      expect(find.textContaining('Unknown occupancy'), findsOneWidget);
    });
  });
}
