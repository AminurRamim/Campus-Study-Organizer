import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'groups_screen.dart';
import 'planner_screen.dart';
import 'rooms_screen.dart';
import 'timer_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget { const HomeScreen({super.key}); @override State<HomeScreen> createState()=>_HomeScreenState(); }
class _HomeScreenState extends State<HomeScreen> {
  int _index=0;
  static const _pages=[RoomsScreen(),GroupsScreen(),PlannerScreen(),TimerScreen()];
  static const _titles=['Campus rooms','Study groups','Study planner','Focus timer'];
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(_titles[_index]),actions:[IconButton(tooltip:'Profile and preferences',onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ProfileScreen())),icon:const Icon(Icons.person_outline)),IconButton(tooltip:'Sign out',onPressed:()=>FirebaseAuth.instance.signOut(),icon:const Icon(Icons.logout))]),body:IndexedStack(index:_index,children:_pages),bottomNavigationBar:NavigationBar(selectedIndex:_index,onDestinationSelected:(v)=>setState(()=>_index=v),destinations:const [NavigationDestination(icon:Icon(Icons.meeting_room_outlined),label:'Rooms'),NavigationDestination(icon:Icon(Icons.groups_outlined),label:'Groups'),NavigationDestination(icon:Icon(Icons.calendar_month_outlined),label:'Planner'),NavigationDestination(icon:Icon(Icons.timer_outlined),label:'Timer')]));
}
