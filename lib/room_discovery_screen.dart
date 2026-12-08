import 'package:flutter/material.dart';

enum OccupancyFreshness { normal, stale, unknown, full }

class StudyRoom {
  final String id;
  final String name;
  final int capacity;
  final int currentOccupancy;
  final List<String> amenities;
  final DateTime? updatedAt;

  const StudyRoom({
    required this.id,
    required this.name,
    required this.capacity,
    required this.currentOccupancy,
    required this.amenities,
    required this.updatedAt,
  });

  OccupancyFreshness freshness(DateTime now) {
    if (updatedAt == null || currentOccupancy < 0) {
      return OccupancyFreshness.unknown;
    }
    if (currentOccupancy >= capacity) {
      return OccupancyFreshness.full;
    }
    if (now.difference(updatedAt!).inMinutes > 15) {
      return OccupancyFreshness.stale;
    }
    return OccupancyFreshness.normal;
  }
}

class RoomDiscoveryView extends StatelessWidget {
  final bool isLoading;
  final List<StudyRoom> rooms;
  final int minCapacity;
  final String? requiredAmenity;
  final DateTime now;

  const RoomDiscoveryView({
    super.key,
    required this.isLoading,
    required this.rooms,
    this.minCapacity = 1,
    this.requiredAmenity,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = rooms.where((room) {
      final meetsCapacity = room.capacity >= minCapacity;
      final meetsAmenity = requiredAmenity == null ||
          room.amenities.contains(requiredAmenity);
      return meetsCapacity && meetsAmenity;
    }).toList();

    if (filtered.isEmpty) {
      return const Center(
        child: Text('No rooms match the selected capacity or amenity filter.'),
      );
    }

    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final room = filtered[index];
        final state = room.freshness(now);
        final statusLabel = switch (state) {
          OccupancyFreshness.normal =>
            'Available (${room.currentOccupancy}/${room.capacity})',
          OccupancyFreshness.full =>
            'Full (${room.currentOccupancy}/${room.capacity})',
          OccupancyFreshness.stale =>
            'Stale occupancy (${room.currentOccupancy}/${room.capacity})',
          OccupancyFreshness.unknown => 'Unknown occupancy',
        };

        return ListTile(
          key: Key('room_${room.id}'),
          title: Text(room.name),
          subtitle: Text(
            '${room.amenities.join(', ')} • $statusLabel',
          ),
        );
      },
    );
  }
}
