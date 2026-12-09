import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/firestore_service.dart';

class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({super.key, required this.groupId, required this.groupName});
  final String groupId, groupName;
  @override State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}
class _GroupDetailScreenState extends State<GroupDetailScreen> with SingleTickerProviderStateMixin {
  final _message = TextEditingController();
  final _service = FirestoreService();
  late final TabController _tabs = TabController(length: 2, vsync: this);
  @override void dispose() { _message.dispose(); _tabs.dispose(); super.dispose(); }
  Future<void> _send() async { final text = _message.text; _message.clear(); try { await _service.sendMessage(widget.groupId, text); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); } }
  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(context: context, initialDate: initial.isAfter(DateTime.now()) ? initial : DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (!mounted || date == null) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }
  Future<void> _propose(Map<String,dynamic> group) async {
    final rooms = await FirebaseFirestore.instance.collection('rooms').get();
    if (!mounted) return;
    if (rooms.docs.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No campus rooms are configured yet.'))); return; }
    String roomId = rooms.docs.first.id;
    DateTime start = DateTime.now().add(const Duration(days: 1)); start = DateTime(start.year,start.month,start.day,10);
    DateTime end = start.add(const Duration(hours: 1));
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('Propose a study session'), content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: roomId, decoration: const InputDecoration(labelText: 'Campus room'), items: rooms.docs.map((r) => DropdownMenuItem(value: r.id, child: Text(r.data()['name'] ?? r.id))).toList(), onChanged: (v) { if (v != null) refresh(() => roomId = v); }),
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Starts'), subtitle: Text(start.toString()), trailing: IconButton(icon: const Icon(Icons.edit_calendar), onPressed: () async { final v = await _pickDateTime(start); if (v != null) refresh(() => start = v); })),
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Ends'), subtitle: Text(end.toString()), trailing: IconButton(icon: const Icon(Icons.edit_calendar), onPressed: () async { final v = await _pickDateTime(end); if (v != null) refresh(() => end = v); })),
      ]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Propose'))],
    )));
    if (ok != true) return;
    try { final members = List<String>.from(group['members'] ?? [FirebaseAuth.instance.currentUser!.uid]); await _service.createStudySession(groupId: widget.groupId, roomId: roomId, start: start, end: end, attendeeIds: members); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Session proposed.'))); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
  }
  Future<void> _revise(String sessionId, String roomId, DateTime oldStart, DateTime oldEnd) async {
    var start = oldStart; var end = oldEnd;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(title: const Text('Revise session'), content: Column(mainAxisSize: MainAxisSize.min, children: [ListTile(title: const Text('Starts'), subtitle: Text(start.toString()), onTap: () async { final v = await _pickDateTime(start); if (v != null) refresh(() => start = v); }), ListTile(title: const Text('Ends'), subtitle: Text(end.toString()), onTap: () async { final v = await _pickDateTime(end); if (v != null) refresh(() => end = v); })]), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))])));
    if (ok == true) { try { await _service.updateStudySession(groupId: widget.groupId, sessionId: sessionId, action: 'revise', start: start, end: end, roomId: roomId); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); } }
  }
  Future<void> _leave() async { final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Leave group?'), content: const Text('You will lose access to this group chat and its sessions.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave'))])); if (ok == true) { try { await _service.leaveGroup(widget.groupId); if (mounted) Navigator.pop(context); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); } } }
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.groupName), actions: [IconButton(tooltip: 'Leave group', onPressed: _leave, icon: const Icon(Icons.exit_to_app))], bottom: TabBar(controller: _tabs, tabs: const [Tab(icon: Icon(Icons.chat), text: 'Chat'), Tab(icon: Icon(Icons.event), text: 'Sessions')])), body: TabBarView(controller: _tabs, children: [
    Column(children: [Expanded(child: StreamBuilder(stream: _service.watchMessages(widget.groupId), builder: (context, s) { if (s.hasError) return Center(child: Text('Chat error: ${s.error}')); if (!s.hasData) return const Center(child: CircularProgressIndicator()); final docs = s.data!.docs; return ListView.builder(padding: const EdgeInsets.all(12), itemCount: docs.length, itemBuilder: (context, i) { final d = docs[i].data(); final mine = d['senderId'] == FirebaseAuth.instance.currentUser?.uid; return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: Container(margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.all(12), constraints: const BoxConstraints(maxWidth: 300), decoration: BoxDecoration(color: mine ? Theme.of(context).colorScheme.primaryContainer : Colors.white, borderRadius: BorderRadius.circular(14)), child: Text(d['text'] ?? ''))); }); })), SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [Expanded(child: TextField(controller: _message, maxLength: 2000, decoration: const InputDecoration(hintText: 'Write a message', border: OutlineInputBorder(), counterText: ''), onSubmitted: (_) => _send())), const SizedBox(width: 8), IconButton(onPressed: _send, icon: const Icon(Icons.send))])))]),
    StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: FirebaseFirestore.instance.collection('groups').doc(widget.groupId).snapshots(), builder: (context, groupSnap) { if (!groupSnap.hasData) return const Center(child: CircularProgressIndicator()); final group = groupSnap.data!.data() ?? {}; return Column(children: [Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(onPressed: () => _propose(group), icon: const Icon(Icons.add), label: const Text('Propose session'))), Expanded(child: StreamBuilder(stream: _service.watchGroupSessions(widget.groupId), builder: (context, s) { if (s.hasError) return Center(child: Text('Session error: ${s.error}')); if (!s.hasData) return const Center(child: CircularProgressIndicator()); final docs = s.data!.docs; if (docs.isEmpty) return const Center(child: Text('No sessions proposed yet.')); return ListView.builder(itemCount: docs.length, itemBuilder: (context, i) { final doc = docs[i]; final d = doc.data(); final start = (d['start'] as Timestamp).toDate(); final end = (d['end'] as Timestamp).toDate(); final mine = d['creatorId'] == FirebaseAuth.instance.currentUser?.uid; final status = d['status'] ?? 'scheduled'; return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), child: ListTile(title: Text('${start.toLocal()} – ${end.toLocal()}'), subtitle: Text('Room: ${d['roomId']} · $status'), trailing: PopupMenuButton<String>(onSelected: (v) async { try { if (v == 'accept') await _service.updateStudySession(groupId: widget.groupId, sessionId: doc.id, action: 'accept'); if (v == 'cancel') await _service.updateStudySession(groupId: widget.groupId, sessionId: doc.id, action: 'cancel'); if (v == 'revise') await _revise(doc.id, d['roomId'], start, end); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); } }, itemBuilder: (_) => [if (status == 'scheduled') const PopupMenuItem(value: 'accept', child: Text('Accept')), if (mine || group['owner'] == FirebaseAuth.instance.currentUser?.uid) const PopupMenuItem(value: 'revise', child: Text('Revise')), if (mine || group['owner'] == FirebaseAuth.instance.currentUser?.uid) const PopupMenuItem(value: 'cancel', child: Text('Cancel'))]),)); }); }))]); }),
  ]));
}
