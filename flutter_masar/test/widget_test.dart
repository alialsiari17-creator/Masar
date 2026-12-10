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
      if (call.method == 'flowList') return '[]';
      if (call.method == 'flowSave') return true;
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
    expect(shapeNames, hasLength(4));
    expect(shapeNames, contains('الشمعة'));
    expect(shapeNames, contains('الامتلاء الناعم'));
    expect(shapeNames, contains('الساعة الرملية'));
    expect(shapeNames, contains('دائرة تتمدد من المركز'));
    expect(shapeNames.any((name) => name.contains('الحلقات المتتابعة')), isFalse);
    expect(shapeNames.any((name) => name.contains('نقاط المسار')), isFalse);
    expect(shapeNames.any((name) => name.contains('النبض الدائري')), isFalse);
    expect(shapeNames.any((name) => name.contains('حلزوني')), isFalse);
    expect(shapeNames.any((name) => name.contains('متعرج')), isFalse);
  });


  test('Flow resolves adjacent boundaries and previous/current/next tasks', () {
    const tasks=[FlowTask(title:'بداية اليوم',startMinute:480,endMinute:540),FlowTask(title:'تركيز',startMinute:540,endMinute:630),FlowTask(title:'استراحة',startMinute:630,endMinute:660)];
    expect(resolveFlow(tasks,539).current?.title,'بداية اليوم');
    final at=resolveFlow(tasks,540);expect(at.previous?.title,'بداية اليوم');expect(at.current?.title,'تركيز');expect(at.next?.title,'استراحة');
    final after=resolveFlow(tasks,660);expect(after.current,isNull);expect(after.previous?.title,'استراحة');expect(after.next,isNull);
  });
  test('Flow rejects overlap and reversed intervals', () {
    const ok=[FlowTask(title:'أ',startMinute:480,endMinute:540),FlowTask(title:'ب',startMinute:540,endMinute:600)];expect(validFlowTasks(ok),isTrue);
    expect(validFlowTasks([ok[0],const FlowTask(title:'ج',startMinute:530,endMinute:570)]),isFalse);
    expect(validFlowTasks([const FlowTask(title:'خطأ',startMinute:700,endMinute:690)]),isFalse);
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

  testWidgets('timer artwork is large, digits stay separate, and cancel controls clear the system navigation area', (tester) async {
    for (final size in const [Size(320, 568), Size(360, 800), Size(411, 915)]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      fakeState = {
        'state': 1,
        'left': 61000,
        'total': 3000000,
        'task': 'قراءة',
        'visual': 1,
        'sound': 0,
        'tick': false,
        'focus': false,
        'interval': 0,
      };
      await tester.pumpWidget(const MasarApp());
      await tester.pump(const Duration(milliseconds: 60));
      final art = find.byWidgetPredicate((widget) =>
          widget is CustomPaint && widget.painter is TimerShapePainter);
      expect(art, findsOneWidget);
      final artRect = tester.getRect(art);
      expect(artRect.height, greaterThanOrEqualTo(size.height * .50));
      expect(artRect.width, greaterThanOrEqualTo(size.width * .75));
      expect(tester.getRect(find.text('الوقت المتبقي')).bottom,
          lessThan(artRect.top));
      expect(find.text('إنهاء'), findsOneWidget);
      expect(tester.getRect(find.text('إنهاء')).bottom,
          lessThan(size.height - 24));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetViewPadding();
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