import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/firestore_service.dart';
import 'group_detail_screen.dart';

class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});
  Future<void> _join(BuildContext context) async {
    final id = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Join a study group'), content: TextField(controller: id, decoration: const InputDecoration(labelText: 'Group ID / invite code')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Join'))],
    ));
    if (ok == true) { try { await FirestoreService().joinGroup(id.text.trim()); if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Joined group.'))); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); } }
    id.dispose();
  }
  Future<void> _create(BuildContext context) async {
    final name = TextEditingController(), course = TextEditingController(), cap = TextEditingController(text:'8');
    final result = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Create study group'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Group name')),TextField(controller:course,decoration:const InputDecoration(labelText:'Course code')),TextField(controller:cap,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Capacity'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Create'))]));
    if (result == true) { try { await FirestoreService().createGroup(name:name.text,course:course.text,capacity:int.tryParse(cap.text)??0); } catch(e) { if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e'))); } }
    name.dispose(); course.dispose(); cap.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(floatingActionButton:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.end,children:[FloatingActionButton.small(heroTag:'join',onPressed:()=>_join(context),child:const Icon(Icons.group_add)),const SizedBox(height:8),FloatingActionButton.extended(heroTag:'create',onPressed:()=>_create(context),icon:const Icon(Icons.add),label:const Text('New group'))]),
    body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:FirestoreService().watchGroups(),builder:(context,snapshot){
      if(snapshot.hasError) return Center(child:Text('Could not load groups: ${snapshot.error}'));
      if(!snapshot.hasData) return const Center(child:CircularProgressIndicator());
      if(snapshot.data!.docs.isEmpty) return const Center(child:Text('You have not joined a study group yet.'));
      return ListView.builder(padding:const EdgeInsets.all(16),itemCount:snapshot.data!.docs.length,itemBuilder:(context,i){final doc=snapshot.data!.docs[i];final d=doc.data();return Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.groups)),title:Text(d['name']??'Study group'),subtitle:Text('${d['course']??'Course'} · ${(d['members'] as List?)?.length??0}/${d['capacity']??'?'} members'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>GroupDetailScreen(groupId:doc.id,groupName:d['name']??'Study group')))));});
    }));
}
