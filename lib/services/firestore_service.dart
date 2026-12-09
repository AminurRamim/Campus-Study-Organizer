import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirestoreService {
  FirestoreService({FirebaseFirestore? db, FirebaseFunctions? functions})
      : db = db ?? FirebaseFirestore.instance,
        functions = functions ?? FirebaseFunctions.instance;
  final FirebaseFirestore db;
  final FirebaseFunctions functions;
  String get uid => FirebaseAuth.instance.currentUser!.uid;

  Stream<QuerySnapshot<Map<String, dynamic>>> watchRooms() => db.collection('rooms').orderBy('name').snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> watchGroups() => db.collection('groups').where('members', arrayContains: uid).snapshots();
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchProfile() => db.collection('users').doc(uid).snapshots();
  Future<Map<String, dynamic>?> getProfile() async => (await db.collection('users').doc(uid).get()).data();
  Stream<QuerySnapshot<Map<String, dynamic>>> watchGroupSessions(String groupId) => db.collection('groups').doc(groupId).collection('sessions').orderBy('start').snapshots();

  Future<void> saveProfile({required String displayName, required List<String> courses, required List<Map<String, String>> availability}) async {
    await db.collection('users').doc(uid).set({
      'displayName': displayName.trim(), 'courses': courses, 'availability': availability,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> joinGroupById(String groupId) => joinGroup(groupId);

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMessages(String groupId) => db.collection('groups').doc(groupId).collection('messages').orderBy('createdAt').limit(100).snapshots();
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchTimer(String groupId) => db.collection('groups').doc(groupId).collection('timer').doc('current').snapshots();

  Future<void> createGroup({required String name, required String course, required int capacity}) async {
    if (name.trim().isEmpty || course.trim().isEmpty || capacity < 2 || capacity > 100) {
      throw ArgumentError('Enter a group name, course and capacity between 2 and 100.');
    }
    await db.collection('groups').add({
      'name': name.trim(), 'course': course.trim(), 'owner': uid,
      'members': [uid], 'capacity': capacity,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> joinGroup(String groupId) async {
    await functions.httpsCallable('joinStudyGroup').call({'groupId': groupId});
  }

  Future<void> updateStudySession({required String groupId, required String sessionId, required String action, DateTime? start, DateTime? end, String? roomId}) async {
    await functions.httpsCallable('updateStudySession').call({
      'groupId': groupId, 'sessionId': sessionId, 'action': action,
      if (start != null) 'start': start.toUtc().toIso8601String(),
      if (end != null) 'end': end.toUtc().toIso8601String(),
      if (roomId != null) 'roomId': roomId,
    });
  }

  Future<void> leaveGroup(String groupId) async {
    await functions.httpsCallable('leaveStudyGroup').call({'groupId': groupId});
  }

  Future<void> sendMessage(String groupId, String text) async {
    final clean = text.trim();
    if (clean.isEmpty || clean.length > 2000) throw ArgumentError('Message must be 1–2000 characters.');
    await db.collection('groups').doc(groupId).collection('messages').add({
      'senderId': uid, 'text': clean, 'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> createStudySession({required String groupId, required String roomId,
      required DateTime start, required DateTime end, required List<String> attendeeIds}) async {
    final callable = functions.httpsCallable('createStudySession');
    await callable.call({
      'groupId': groupId, 'roomId': roomId,
      'start': start.toUtc().toIso8601String(), 'end': end.toUtc().toIso8601String(),
      'attendeeIds': attendeeIds,
    });
  }

  Future<void> updateSharedTimer(String groupId, String action, {int? durationSeconds}) async {
    await functions.httpsCallable('updateSharedTimer').call({
      'groupId': groupId, 'action': action, 'durationSeconds': durationSeconds,
    });
  }
}
