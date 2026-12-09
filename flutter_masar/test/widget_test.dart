import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('org.masar.focus/session');
  var fakeState = <String, dynamic>{
    'state': 0,
    'left': 0,
    'total': 0,
    'task': '',
    'visual': 0,
    'sound': 0,
    'tick': false,
    'focus': false,
    'interval': 0,
  };

  setUp(() {
    fakeState = {
      'state': 0,
      'left': 0,
      'total': 0,
      'task': '',
      'visual': 0,
      'sound': 0,
      'tick': false,
      'focus': false,
      'interval': 0,
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'state') return Map<String, dynamic>.from(fakeState);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('clock, monotonic interpolation, and progress boundaries', () {
    expect(clock(3661000), '01:01:01');
    expect(clock(90061000), '25:01:01');
    expect(clock(-1), '00:00:00');
    expect(remainingAt(1000, 450), 550);
    expect(remainingAt(1000, -1), 1000);
    expect(remainingAt(1000, 1600), 0);
    expect(progressOf(1000, 500), .5);
    expect(progressOf(1000, 0), 1);
    expect(progressOf(0, 0), 0);
  });

  test('timer options include a smooth candle and a smooth fill, without spiral or wave styles', () {
    expect(shapeNames, hasLength(10));
    expect(shapeNames, contains('الشمعة'));
    expect(shapeNames, contains('الامتلاء الناعم'));
    expect(shapeNames.any((name) => name.contains('حلزوني')), isFalse);
    expect(shapeNames.any((name) => name.contains('متعرج')), isFalse);
  });

  testWidgets('Arabic home screen offers a new session', (tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Masar'), findsOneWidget);
    expect(find.text('مساحة تركيزك'), findsOneWidget);
    expect(find.text('اضبط جلسة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('active session exposes pause, resume, and finish state correctly', (tester) async {
    fakeState = {
      'state': 1,
      'left': 61000,
      'total': 3000000,
      'task': 'قراءة',
      'visual': 5,
      'sound': 0,
      'tick': false,
      'focus': false,
      'interval': 0,
    };
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('إيقاف مؤقت'), findsOneWidget);
    expect(find.text('إنهاء'), findsOneWidget);
    expect(find.text('قراءة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}