import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus/main.dart';
void main(){ TestWidgetsFlutterBinding.ensureInitialized(); const channel=MethodChannel('org.masar.focus/session'); setUp((){TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel,(call) async {if(call.method=='state') return <String,dynamic>{'state':0,'left':0,'total':0,'task':'','visual':0,'sound':0,'tick':false,'focus':false,'interval':0};return null;});}); tearDown((){TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel,null);});
 test('clock and progress boundary values',(){expect(clock(3661000),'01:01:01');expect(clock(-1),'00:00:00');expect(progressOf(1000,500),.5);expect(progressOf(1000,0),1);expect(progressOf(0,0),0);});
 testWidgets('Arabic interface and timer controls', (tester) async {await tester.pumpWidget(const MasarApp());await tester.pump(const Duration(milliseconds:50));expect(find.text('مسار التركيز'),findsOneWidget);expect(find.text('ابدأ المهمة'),findsOneWidget);expect(find.text('مهمتك الآن'),findsOneWidget);await tester.pumpWidget(const SizedBox());}); }
