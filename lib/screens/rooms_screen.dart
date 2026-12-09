import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class RoomsScreen extends StatefulWidget { const RoomsScreen({super.key}); @override State<RoomsScreen> createState()=>_RoomsScreenState(); }
class _RoomsScreenState extends State<RoomsScreen> {
  final _capacity = TextEditingController();
  String _amenity = 'Any amenity';
  bool _availableOnly = false;
  @override void dispose(){_capacity.dispose();super.dispose();}
  String _status(Map<String,dynamic> d) {
    final cap=(d['capacity'] as num?)?.toInt()??0, occ=(d['currentOccupancy'] as num?)?.toInt(); final ts=d['updatedAt'];
    if(cap<=0||occ==null||occ<0||occ>cap||ts is! Timestamp) return 'Occupancy unknown';
    if(DateTime.now().difference(ts.toDate())>const Duration(minutes:15)) return 'Stale data · $occ/$cap';
    if(occ>=cap) return 'Full · $occ/$cap'; return 'Available · $occ/$cap';
  }
  @override Widget build(BuildContext context)=>StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:FirebaseFirestore.instance.collection('rooms').orderBy('name').snapshots(),builder:(context,s){
    if(s.hasError)return Center(child:Text('Could not load rooms: ${s.error}')); if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final docs=s.data!.docs; final allAmenities=docs.expand((d)=>(d.data()['amenities'] as List? ?? const []).whereType<String>()).toSet().toList()..sort();
    final filtered=docs.where((doc){final d=doc.data(); final min=int.tryParse(_capacity.text)??0; final cap=(d['capacity'] as num?)?.toInt()??0; final amenities=(d['amenities'] as List? ?? const []).whereType<String>(); final status=_status(d); return cap>=min&&(_amenity=='Any amenity'||amenities.contains(_amenity))&&(!_availableOnly||status.startsWith('Available'));}).toList();
    return Column(children:[Padding(padding:const EdgeInsets.fromLTRB(16,12,16,4),child:Row(children:[Expanded(child:TextField(controller:_capacity,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Minimum seats',prefixIcon:Icon(Icons.people),border:OutlineInputBorder()),onChanged:(_)=>setState((){}))),const SizedBox(width:8),Expanded(child:DropdownButtonFormField<String>(value:_amenity,decoration:const InputDecoration(labelText:'Amenity',border:OutlineInputBorder()),items:['Any amenity',...allAmenities].map((a)=>DropdownMenuItem(value:a,child:Text(a,overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setState(()=>_amenity=v??'Any amenity')))])),SwitchListTile(title:const Text('Available rooms only'),value:_availableOnly,onChanged:(v)=>setState(()=>_availableOnly=v)),Expanded(child:filtered.isEmpty?const Center(child:Text('No rooms match these filters.')):ListView.separated(padding:const EdgeInsets.all(16),itemCount:filtered.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(context,i){final d=filtered[i].data();final amenities=(d['amenities'] as List? ?? const []).whereType<String>().toList();return Card(child:ListTile(leading:const CircleAvatar(child:Icon(Icons.meeting_room)),title:Text(d['name'] as String? ?? 'Unnamed room'),subtitle:Text('${amenities.join(' · ')}\n${_status(d)}'),isThreeLine:true));}))]);
  });
}
