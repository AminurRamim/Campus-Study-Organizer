import 'package:flutter/material.dart';

enum OccupancyFreshness { normal, stale, unknown, full }

class StudyRoom {
  const StudyRoom({required this.id, required this.name, required this.capacity,
    required this.currentOccupancy, required this.amenities, required this.updatedAt});
  final String id, name;
  final int capacity, currentOccupancy;
  final List<String> amenities;
  final DateTime? updatedAt;

  OccupancyFreshness freshness(DateTime now, {Duration maxAge = const Duration(minutes: 15)}) {
    if (capacity <= 0 || currentOccupancy < 0 || currentOccupancy > capacity || updatedAt == null) {
      return OccupancyFreshness.unknown;
    }
    if (updatedAt!.isAfter(now.add(const Duration(minutes: 2))) || now.difference(updatedAt!) > maxAge) {
      return OccupancyFreshness.stale;
    }
    if (currentOccupancy == capacity) return OccupancyFreshness.full;
    return OccupancyFreshness.normal;
  }
}

class RoomDiscoveryView extends StatelessWidget {
  const RoomDiscoveryView({super.key, required this.isLoading, required this.rooms,
    this.minCapacity = 1, this.requiredAmenity, required this.now, this.error});
  final bool isLoading;
  final List<StudyRoom> rooms;
  final int minCapacity;
  final String? requiredAmenity;
  final DateTime now;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Center(child: Text('Unable to load rooms: $error'));
    if (minCapacity < 1) return const Center(child: Text('Minimum capacity must be at least 1.'));
    final filtered = rooms.where((r) => r.capacity >= minCapacity &&
      (requiredAmenity == null || r.amenities.contains(requiredAmenity))).toList();
    if (filtered.isEmpty) return const Center(child: Text('No rooms match the selected filters.'));
    return ListView.builder(itemCount: filtered.length, itemBuilder: (context,index) {
      final room = filtered[index];
      final freshness = room.freshness(now);
      final label = switch (freshness) {
        OccupancyFreshness.normal => 'Available · ${room.currentOccupancy}/${room.capacity}',
        OccupancyFreshness.full => 'Full · ${room.currentOccupancy}/${room.capacity}',
        OccupancyFreshness.stale => 'Stale occupancy data',
        OccupancyFreshness.unknown => 'Occupancy unknown',
      };
      return ListTile(key: ValueKey('room_${room.id}'), title: Text(room.name),
        subtitle: Text('${room.amenities.join(' · ')}\n$label'), isThreeLine: true);
    });
  }
}
