import 'package:flutter_test/flutter_test.dart';
import 'package:focusnflow/room_discovery_screen.dart';

void main() {
  final now = DateTime(2026, 12, 8, 12);
  StudyRoom room({int capacity=10,int occupancy=4,DateTime? updated}) => StudyRoom(
    id:'r',name:'Library',capacity:capacity,currentOccupancy:occupancy,
    amenities:const ['Whiteboard'],updatedAt:updated??now);
  test('freshness distinguishes fresh, stale, unknown, and full occupancy', () {
    expect(room().freshness(now),OccupancyFreshness.normal);
    expect(room(updated:now.subtract(const Duration(minutes:16))).freshness(now),OccupancyFreshness.stale);
    expect(room().copyWithNotAvailable().freshness(now),OccupancyFreshness.unknown);
    expect(room(capacity:10,occupancy:10).freshness(now),OccupancyFreshness.full);
  });
}

extension on StudyRoom {
  StudyRoom copyWithNotAvailable() => StudyRoom(id:id,name:name,capacity:capacity,
    currentOccupancy:currentOccupancy,amenities:amenities,updatedAt:null);
}
