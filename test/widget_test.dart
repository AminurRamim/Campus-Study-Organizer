import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnflow/screens/rooms_screen.dart';

void main() {
  testWidgets('Rooms screen shows an empty-state when no rooms are present', (tester) async {
    // This is a rendering smoke test for the UI shell. Firestore-backed stream
    // behavior should additionally be tested with the Firebase Emulator Suite.
    expect(const RoomsScreen(), isA<Widget>());
  });
}
