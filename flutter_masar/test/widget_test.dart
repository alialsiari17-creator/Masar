import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus/main.dart';

void expectNoFlutterExceptionAt(WidgetTester tester, String stage) {
  final error = tester.takeException();
  if (error != null) {
    print('FLOW_LAYOUT_STAGE_BEGIN: $stage');
    print(error);
    debugDumpRenderTree();
    print('FLOW_LAYOUT_STAGE_END: $stage');
  }
  expect(error, isNull, reason: stage);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('org.masar.focus/session');
  var fakeState = <String, dynamic>{};
  var fakeFlowData = '[]';
  String? fakeFlowFileImport;
  final exportedFlowFiles = <String>[];
  final savedFlowData = <String>[];
  final savedSettings = <Map<String, dynamic>>[];
  setUp(() {
    paletteSelection.value = 0;
    highContrastSelection.value = false;
    savedSettings.clear();
    fakeFlowData = '[]';
    fakeFlowFileImport = null;
    exportedFlowFiles.clear();
    savedFlowData.clear();
    fakeState = {'state': 0, 'left': 0, 'total': 0, 'task': '', 'visual': 0,
      'sound': 0, 'tick': false, 'focus': false, 'interval': 0, 'highContrast': false};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'settings') {
          final settings = Map<String, dynamic>.from(call.arguments as Map);
          savedSettings.add(settings);
          fakeState.addAll(settings);
          return null;
        }
        if (call.method == 'state') return Map<String, dynamic>.from(fakeState);
        if (call.method == 'flowList') return fakeFlowData;
        if (call.method == 'flowSave') { savedFlowData.add((call.arguments as Map)['json'] as String); return true; }
        if (call.method == 'flowExportFile') { exportedFlowFiles.add((call.arguments as Map)['json'] as String); return true; }
        if (call.method == 'flowImportFile') return fakeFlowFileImport;
        return null;
      });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
    .setMockMethodCallHandler(channel, null));

  test('clock and progress boundaries', () {
    expect(clock(3661000), '01:01:01'); expect(clock(90061000), '25:01:01'); expect(clock(-1), '00:00:00');
    expect(remainingAt(1000, 450), 550); expect(remainingAt(1000, -1), 1000); expect(remainingAt(1000, 1600), 0);
    expect(progressOf(1000, 500), .5); expect(progressOf(1000, 0), 1); expect(progressOf(0, 0), 0);
  });
  test('circle expansion stays within its paint box and reaches its edges', () {
    for (final size in const [Size(360, 245), Size(360, 800)]) {
      final maxRadius = math.sqrt(size.width * size.width + size.height * size.height) * .5;
      expect(circleExpansionRadius(size, 0), greaterThan(0));
      expect(circleExpansionRadius(size, 1), closeTo(maxRadius, 1e-9));
      expect(circleExpansionRadius(size, 1), lessThanOrEqualTo(maxRadius));
    }
  });

  test('visual direction and response never change timer time math', () {
    expect(visualProgressOf(0,1,false),0); expect(visualProgressOf(1,1,false),1);
    expect(visualProgressOf(.5,1,false),.5); expect(visualProgressOf(0,1,true),1);
    expect(visualProgressOf(1,1,true),0); expect(visualProgressOf(.5,0,false),lessThan(.5));
    expect(visualProgressOf(.5,2,false),greaterThan(.5)); expect(progressOf(60000,30000),.5);
  });

  test('thirteen timer visuals retain the ten originals and add three orbit designs', () {
    expect(shapeNames, hasLength(13)); expect(shapeNames, contains('الشمعة')); expect(shapeNames, contains('الامتلاء'));
    expect(shapeNames, contains('الساعة الرملية'));
    expect(shapeNames.any((n) => n.contains('حلزوني') || n.contains('متعرج') || n.contains('حلقات')), isFalse);
  });
  test('Flow step completion round-trips and legacy string steps remain unchecked', () {
    const task=FlowTask(title:'كتابة',startMinute:540,endMinute:600,subtasks:['مسودة','مراجعة'],completedSubtasks:[true,false],resumeNote:'ابدأ من الفقرة الثانية');
    final restored=FlowTask.fromJson(task.toJson());
    expect(restored.subtasks, ['مسودة','مراجعة']); expect(restored.completedSubtaskCount,1);
    expect(restored.isSubtaskComplete(0),isTrue); expect(restored.isSubtaskComplete(1),isFalse);
    expect(restored.resumeNote,'ابدأ من الفقرة الثانية');
    final old=FlowTask.fromJson({'title':'قديم','startMinute':0,'endMinute':30,'subtasks':['خطوة قديمة']});
    expect(old.subtasks,['خطوة قديمة']); expect(old.completedSubtaskCount,0); expect(old.resumeNote,'');
  });
  test('Flow JSON import validates limits and preserves valid completion states', () {
    final legacy=parseFlowImport(jsonEncode([{'title':'كتابة','startMinute':540,'endMinute':600,'subtasks':['مسودة']} ]));
    expect(legacy.single.subtasks,['مسودة']); expect(legacy.single.completedSubtaskCount,0);
    final current=parseFlowImport(jsonEncode([{'title':'كتابة','startMinute':540,'endMinute':600,'subtasks':[{'title':'مراجعة','done':true}]}]));
    expect(current.single.completedSubtaskCount,1);
    expect(()=>parseFlowImport('{broken'),throwsFormatException);
    expect(()=>parseFlowImport(jsonEncode([{'title':'أ','startMinute':540,'endMinute':600},'bad'])),throwsFormatException);
    expect(()=>parseFlowImport(jsonEncode([{'title':'أ','startMinute':540,'endMinute':600},{'title':'ب','startMinute':550,'endMinute':610}])),throwsFormatException);
    expect(()=>parseFlowImport('['+(' '*262145)+']'),throwsFormatException);
  });
  test('duration suggestion uses only recent valid sessions', () {
    expect(recommendedDuration([]),0);
    expect(recommendedDuration([20,40,60]),40);
    expect(recommendedDuration([10,20,30,40,50,60]),40);
    expect(recommendedDuration([0,2000,25,35]),30);
  });
  test('Flow resolves adjacent boundaries automatically', () {
    const tasks = [FlowTask(title: 'بداية اليوم', startMinute: 480, endMinute: 540),
      FlowTask(title: 'تركيز', startMinute: 540, endMinute: 630), FlowTask(title: 'استراحة', startMinute: 630, endMinute: 660)];
    expect(resolveFlow(tasks, 539).current?.title, 'بداية اليوم'); final at = resolveFlow(tasks, 540);
    expect(at.previous?.title, 'بداية اليوم'); expect(at.current?.title, 'تركيز'); expect(at.next?.title, 'استراحة');
    final after = resolveFlow(tasks, 660); expect(after.current, isNull); expect(after.previous?.title, 'استراحة'); expect(after.next, isNull);
  });
  test('Flow session preparation derives remaining time and first incomplete step', () {
    const task = FlowTask(title: 'كتابة', startMinute: 540, endMinute: 600,
      subtasks: ['مسودة', 'مراجعة', 'تدقيق'], completedSubtasks: [true, false, false]);
    expect(remainingFlowMinutes(task, 555), 45);
    expect(remainingFlowMinutes(task, 600), 0);
    expect(firstIncompleteFlowStep(task), 'مراجعة');
    const done = FlowTask(title: 'مكتملة', startMinute: 540, endMinute: 600,
      subtasks: ['أ', 'ب'], completedSubtasks: [true, true]);
    expect(firstIncompleteFlowStep(done), '');
  });

  test('Flow delay proposals shift selected and later tasks and preserve details', () {
    const tasks = [
      FlowTask(title: 'الأولى', startMinute: 480, endMinute: 540),
      FlowTask(title: 'الثانية', startMinute: 570, endMinute: 630,
        subtasks: ['مراجعة'], completedSubtasks: [true], resumeNote: 'ابدأ من الجدول'),
      FlowTask(title: 'الثالثة', startMinute: 660, endMinute: 720),
    ];
    final result = proposeFlowReschedule(tasks, 1, 25);
    expect(result.map((t) => [t.startMinute, t.endMinute]).toList(), [[480, 540], [595, 655], [685, 745]]);
    expect(result[1].completedSubtaskCount, 1); expect(result[1].resumeNote, 'ابدأ من الجدول');
    expect(validFlowTasks(result), isTrue);
  });
  test('Flow delay proposals reject invalid selections, durations and end-of-day overflow', () {
    const tasks = [FlowTask(title: 'آخر اليوم', startMinute: 1400, endMinute: 1430)];
    expect(() => proposeFlowReschedule(tasks, -1, 10), throwsFormatException);
    expect(() => proposeFlowReschedule(tasks, 0, 0), throwsFormatException);
    expect(() => proposeFlowReschedule(tasks, 0, 721), throwsFormatException);
    expect(() => proposeFlowReschedule(tasks, 0, 20), throwsFormatException);
  });

  test('Flow rejects overlaps, reversed intervals and blank titles', () {
    const first = FlowTask(title: 'أ', startMinute: 480, endMinute: 540), second = FlowTask(title: 'ب', startMinute: 540, endMinute: 600);
    expect(validFlowTasks([first, second]), isTrue);
    expect(validFlowTasks([first, const FlowTask(title: 'ج', startMinute: 530, endMinute: 570)]), isFalse);
    expect(validFlowTasks([const FlowTask(title: 'خطأ', startMinute: 700, endMinute: 690)]), isFalse);
    expect(validFlowTasks([const FlowTask(title: ' ', startMinute: 700, endMinute: 710)]), isFalse);
  });
  testWidgets('Flow delay preview requires approval and supports undo', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1; tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    const tasks = [FlowTask(title: 'مهمة أولى', startMinute: 540, endMinute: 600), FlowTask(title: 'مهمة ثانية', startMinute: 620, endMinute: 680)];
    final originalJson = jsonEncode(tasks.map((t) => t.toJson()).toList()); fakeFlowData = originalJson;
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 80));
    await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'), 120, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('إدارة')); await tester.tap(find.text('إدارة')); await tester.pumpAndSettle();
    final reschedule = find.byKey(const ValueKey<String>('flow-reschedule'));
    await tester.ensureVisible(reschedule); await tester.tap(reschedule); await tester.pumpAndSettle();
    final taskPicker = find.byKey(const ValueKey<String>('flow-delay-task-picker'));
    await tester.tap(taskPicker); await tester.pumpAndSettle();
    await tester.tap(find.text('مهمة ثانية').last); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey<String>('flow-delay-minutes')), '15');
    await tester.tap(find.text('مراجعة الاقتراح')); await tester.pumpAndSettle();
    expect(find.textContaining('بعد: 09:15–10:15'), findsNothing, reason: 'the unselected first task must stay unchanged');
    expect(find.textContaining('بعد: 10:35–11:35'), findsOneWidget);
    expect(savedFlowData, isEmpty, reason: 'reviewing must not save the proposal');
    await tester.tap(find.byKey(const ValueKey<String>('flow-reschedule-confirm'))); await tester.pumpAndSettle();
    expect(savedFlowData, isNotEmpty);
    final shifted = (jsonDecode(savedFlowData.last) as List).cast<Map>();
    expect(shifted[0]['startMinute'], 540); expect(shifted[1]['startMinute'], 635);
    expect(find.text('تراجع'), findsOneWidget, reason: 'the undo action must be visible after the editor closes');
    await tester.tap(find.text('تراجع')); await tester.pumpAndSettle();
    expect(jsonDecode(savedFlowData.last), jsonDecode(originalJson)); expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });

  testWidgets('Flow import confirms replacement and exposes an undo backup', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1; tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    const original = FlowTask(title: 'الخطة الأصلية', startMinute: 540, endMinute: 600,
      subtasks: ['مسودة'], completedSubtasks: [true], resumeNote: 'ابدأ من الملاحظة');
    const imported = FlowTask(title: 'الخطة الجديدة', startMinute: 620, endMinute: 680);
    fakeFlowData = jsonEncode([original.toJson()]);
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 80));
    await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'), 120, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('إدارة')); await tester.tap(find.text('إدارة')); await tester.pumpAndSettle();
    final importButton = find.text('استيراد');
    await tester.ensureVisible(importButton); await tester.tap(importButton); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey<String>('flow-import-json')), jsonEncode([imported.toJson()]));
    await tester.tap(find.text('مراجعة الاستيراد')); await tester.pumpAndSettle();
    expect(find.text('مراجعة استيراد فلو'), findsOneWidget);
    await tester.tap(find.text('استبدال الخطة')); await tester.pumpAndSettle();
    expect((jsonDecode(savedFlowData.last) as List).single['title'], 'الخطة الجديدة');
    expect(find.text('تراجع'), findsOneWidget);
    await tester.tap(find.text('تراجع')); await tester.pumpAndSettle();
    final restored = (jsonDecode(savedFlowData.last) as List).single as Map;
    expect(restored['title'], 'الخطة الأصلية');
    expect((restored['subtasks'] as List).single['done'], isTrue);
    expect(restored['resumeNote'], 'ابدأ من الملاحظة');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });

  testWidgets('Flow checklist updates and saves the selected completion state', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    const task=FlowTask(title:'مهمة اختبار',startMinute:0,endMinute:1440,subtasks:['الخطوة الأولى','الخطوة الثانية']);
    fakeFlowData=jsonEncode([task.toJson()]);
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds:80));
    await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'),120,scrollable:find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('إدارة'));
    await tester.tap(find.text('إدارة'));
    await tester.pumpAndSettle();
    final step=find.byKey(const ValueKey<String>('flow-step-check-0-0'));
    await tester.ensureVisible(step);
    await tester.tap(find.descendant(of:step,matching:find.byType(Checkbox)));
    await tester.pump(const Duration(milliseconds:80));
    expect(savedFlowData,isNotEmpty);
    final saved=jsonDecode(savedFlowData.last) as List;
    final savedTask=saved.single as Map;
    expect((savedTask['subtasks'] as List).first['done'],isTrue);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });

  testWidgets('home keeps timer, controls and Flow available', (tester) async {
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Masar'), findsOneWidget); expect(find.text('مساحة تركيزك'), findsOneWidget); expect(find.text('اضبط جلسة'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'), 160, scrollable: find.byType(Scrollable).first);
    expect(find.text('فلو | خطة اليوم'), findsOneWidget); expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('timer digits are separate and controls stay above system navigation on compact and tall screens', (tester) async {
    for (final size in const [Size(320, 568), Size(360, 800), Size(411, 915)]) {
      tester.view.devicePixelRatio = 1; tester.view.physicalSize = size; tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      fakeState = {'state': 1, 'left': 61000, 'total': 3000000, 'task': 'قراءة', 'visual': 1, 'sound': 0, 'tick': false, 'focus': false, 'interval': 0};
      await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 60));
      final art = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is TimerShapePainter); expect(art, findsOneWidget);
      final rect = tester.getRect(art); expect(rect.height, greaterThanOrEqualTo(245)); expect(rect.width, greaterThanOrEqualTo(size.width * .75));
      expect(tester.getRect(find.text('الوقت المتبقي')).bottom, lessThan(rect.top));
      expect(tester.getRect(find.text('إنهاء')).bottom, lessThan(size.height - 24)); expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });
  testWidgets('fullscreen artwork reaches all viewport edges and controls stay safe', (tester) async {
    tester.view.devicePixelRatio = 1; tester.view.physicalSize = const Size(360, 800); tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byTooltip('عرض كامل')); await tester.pump(const Duration(milliseconds: 250));
    final art = find.byKey(const ValueKey<String>('timer-art-expanded')); expect(art, findsOneWidget);
    expect(tester.widget<CustomPaint>(art).painter, isA<TimerShapePainter>());
    expect(tester.getRect(art).top, greaterThanOrEqualTo(24)); expect(tester.getRect(art).bottom, lessThanOrEqualTo(776));
    expect(tester.getRect(find.text('اضبط جلسة')).bottom, lessThan(800 - 24)); expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink()); tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });
  testWidgets('all ten timer choices can be tapped and expose the selected state', (tester) async {
    final semantics = tester.ensureSemantics(); tester.view.devicePixelRatio = 1; tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byTooltip('الإعدادات')); await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < shapeNames.length; i++) {
      final option = find.byKey(ValueKey<String>('timer-option-$i')); await tester.ensureVisible(option); await tester.pumpAndSettle();
      final rect = tester.getRect(option); expect(rect.top, greaterThanOrEqualTo(0), reason: shapeNames[i]);
      expect(rect.bottom, lessThanOrEqualTo(800), reason: shapeNames[i]);
      expect(rect.width, greaterThanOrEqualTo(48), reason: 'touch width: ${shapeNames[i]}');
      expect(rect.height, greaterThanOrEqualTo(48), reason: 'touch height: ${shapeNames[i]}');
      await tester.tap(option); await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getSemantics(option).hasFlag(SemanticsFlag.isSelected), isTrue, reason: 'selection: ${shapeNames[i]}');
    }
    expect(tester.takeException(), isNull); await tester.pumpWidget(const SizedBox.shrink()); semantics.dispose();
    tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });
  testWidgets('hiding artwork collapses its space while keeping the timer and controls', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    fakeState = {'state': 1, 'left': 61000, 'total': 3000000, 'task': 'قراءة', 'visual': 10,
      'sound': 0, 'tick': false, 'focus': false, 'interval': 0};
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('الوقت المتبقي'), findsOneWidget);
    expect(find.text('إيقاف مؤقت'), findsOneWidget);
    expect(find.text('إنهاء'), findsOneWidget);
    final art = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is TimerShapePainter);
    expect(art, findsOneWidget);
    expect(tester.getSize(art).height, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetViewPadding();
  });
  testWidgets('current Flow task prepares a reviewable session without starting it', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    const task = FlowTask(title: 'جلسة قراءة', startMinute: 0, endMinute: 1440,
      subtasks: ['تمهيد', 'قراءة الفصل', 'مراجعة'],
      completedSubtasks: [true, false, false], resumeNote: 'ابدأ عند القسم الثالث');
    fakeFlowData = jsonEncode([task.toJson()]);
    fakeState = {'state': 0, 'left': 0, 'total': 0, 'task': '', 'visual': 0,
      'sound': 0, 'tick': false, 'focus': false, 'interval': 0};
    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();
    final setup = find.byKey(const ValueKey<String>('flow-current-session-setup'));
    await tester.ensureVisible(setup);
    expect(setup, findsOneWidget);
    await tester.tap(setup);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const ValueKey<String>('session-task-title'))).controller!.text, 'جلسة قراءة');
    final minutes = int.parse(tester.widget<TextField>(find.byKey(const ValueKey<String>('session-duration-minutes'))).controller!.text);
    expect(minutes, inInclusiveRange(1, 1440));
    expect(tester.widget<TextField>(find.byKey(const ValueKey<String>('session-first-step'))).controller!.text, 'قراءة الفصل');
    expect(tester.widget<TextField>(find.byKey(const ValueKey<String>('session-resume-note'))).controller!.text, 'ابدأ عند القسم الثالث');
    expect(fakeState['state'], 0, reason: 'the CTA prepares values but does not start the timer');
    expect(savedSettings, isEmpty, reason: 'the user must review and choose Start');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
  });

  testWidgets('active timer has pause and finish actions', (tester) async {
    fakeState = {'state': 1, 'left': 61000, 'total': 3000000, 'task': 'قراءة', 'visual': 9, 'sound': 0, 'tick': false, 'focus': false, 'interval': 0};
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('إيقاف مؤقت'), findsOneWidget); expect(find.text('إنهاء'), findsOneWidget); expect(find.text('قراءة'), findsOneWidget);
    expect(tester.takeException(), isNull); await tester.pumpWidget(const SizedBox.shrink());
  });

    testWidgets('timer options reflow and keep labels readable at 200% text scale on a compact screen', (tester) async {
      addTearDown(() => tester.platformDispatcher.clearAllTestValues());
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(const MasarApp());
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull, reason: 'home layout at 200% text scale');
      await tester.tap(find.byTooltip('الإعدادات'));
      await tester.pumpAndSettle();
      final prefsException = tester.takeException();
if (prefsException is FlutterError) {
  print('PREFERENCES_OVERFLOW_DIAGNOSTIC_BEGIN');
  print(prefsException.toStringDeep());
  print('PREFERENCES_OVERFLOW_DIAGNOSTIC_END');
}
expect(prefsException, isNull, reason: 'preferences sheet layout at 200% text scale');
      final first = find.byKey(const ValueKey<String>('timer-option-0'));
      expect(tester.getRect(first).width, greaterThan(250), reason: 'large text and compact width should use a single-column option list');
      for (var i = 0; i < shapeNames.length; i++) {
        final option = find.byKey(ValueKey<String>('timer-option-$i'));
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        final rect = tester.getRect(option);
        expect(rect.left, greaterThanOrEqualTo(0), reason: shapeNames[i]);
        expect(rect.right, lessThanOrEqualTo(320), reason: shapeNames[i]);
        expect(rect.width, greaterThanOrEqualTo(250), reason: shapeNames[i]);
        final label = tester.renderObject<RenderParagraph>(find.text(shapeNames[i]));
        expect(label.didExceedMaxLines, isFalse, reason: 'label should not be truncated at 200%: ${shapeNames[i]}');
        await tester.tap(option);
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.getSemantics(option).hasFlag(SemanticsFlag.isSelected), isTrue, reason: shapeNames[i]);
        expect(tester.takeException(), isNull, reason: shapeNames[i]);
      }
      final soundPicker = find.byKey(const ValueKey<String>('sound-picker'));
expect(soundPicker, findsOneWidget);
await tester.ensureVisible(soundPicker);
await tester.pumpAndSettle();
await tester.tap(soundPicker);
await tester.pumpAndSettle();
expect(tester.takeException(), isNull, reason: 'sound menu at 200% text scale');
await tester.tap(find.text('جرس').last);
await tester.pumpAndSettle();
expect(tester.takeException(), isNull, reason: 'sound selection at 200% text scale');
semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewPadding();
    });


testWidgets('expanded timer keeps controls safe at 200% text scale on compact screen', (tester) async {
  addTearDown(() => tester.platformDispatcher.clearAllTestValues());
  tester.platformDispatcher.textScaleFactorTestValue = 2.0;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  fakeState = {'state': 1, 'left': 61000, 'total': 3000000, 'task': 'قراءة', 'visual': 0,
    'sound': 0, 'tick': false, 'focus': false, 'interval': 0};
  await tester.pumpWidget(const MasarApp());
  await tester.pump(const Duration(milliseconds: 60));
  await tester.scrollUntilVisible(find.byTooltip('عرض كامل'), 120,
      scrollable: find.byType(Scrollable).first);
  await tester.pump(const Duration(milliseconds: 60));
  expect(find.byTooltip('عرض كامل').hitTestable(), findsOneWidget, reason: 'fullscreen button must accept taps');
  await tester.tap(find.byTooltip('عرض كامل'));
  // The live timer intentionally keeps its ticker active; use bounded frames.
  await tester.pump(const Duration(milliseconds: 250));
  expect(tester.takeException(), isNull, reason: 'expanded screen at 200% text scale');
  final art = find.byKey(const ValueKey<String>('timer-art-expanded'));
  expect(art, findsOneWidget);
  expect(tester.widget<CustomPaint>(art).painter, isA<TimerShapePainter>());
  expect(tester.getRect(art).top, greaterThanOrEqualTo(24)); expect(tester.getRect(art).bottom, lessThanOrEqualTo(544));
  expect(find.text('إيقاف مؤقت'), findsOneWidget);
  expect(find.text('إنهاء'), findsOneWidget);
  expect(tester.getRect(find.text('إنهاء')).bottom, lessThan(544));
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
  tester.view.resetViewPadding();
});
testWidgets('running timer preserves remaining time when entering and leaving fullscreen', (tester) async {
  addTearDown(() => tester.platformDispatcher.clearAllTestValues());
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 800);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  fakeState = {'state': 1, 'left': 300000, 'total': 300000, 'task': 'قراءة',
    'visual': 0, 'sound': 0, 'tick': false, 'focus': false, 'interval': 0, 'reduceMotion': true};

  await tester.pumpWidget(const MasarApp());
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1300)));
  await tester.pump(const Duration(milliseconds: 1));

  int readClockSeconds(String clockKey) {
    final switcher = tester.widget<AnimatedSwitcher>(
      find.byKey(ValueKey<String>(clockKey)),
    );
    // AnimatedSwitcher may retain its outgoing child during a visual transition.
    // Read its current child so the assertion checks the visible timer value only.
    final value = (switcher.child as Text).data!;
    expect(RegExp(r'^\d{2}:\d{2}:\d{2}$').hasMatch(value), isTrue,
        reason: 'the active timer reading should be formatted as HH:MM:SS: $value');
    final parts = value.split(':').map(int.parse).toList();
    return parts[0] * 3600 + parts[1] * 60 + parts[2];
  }

  final beforeFullscreen = readClockSeconds('timer-clock-inline');
  expect(beforeFullscreen, lessThanOrEqualTo(300), reason: 'the inline timer must not exceed its saved starting duration');
  await tester.tap(find.byTooltip('عرض كامل'));
  await tester.pump(const Duration(milliseconds: 260));
  final inFullscreen = readClockSeconds('timer-clock-expanded');
  expect(inFullscreen, lessThan(beforeFullscreen), reason: 'the running timer must continue counting down when fullscreen rebuilds the view');
  expect(inFullscreen, greaterThan(0));

  await tester.tap(find.byTooltip('عودة'));
  await tester.pump(const Duration(milliseconds: 260));
  final afterReturn = readClockSeconds('timer-clock-inline');
  expect(afterReturn, lessThanOrEqualTo(inFullscreen), reason: 'leaving fullscreen must not restore the original duration');
  expect(afterReturn, greaterThan(0));
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
});

testWidgets('Flow editor can add a task at 200% text scale on compact screen', (tester) async {
  addTearDown(() => tester.platformDispatcher.clearAllTestValues());
  tester.platformDispatcher.textScaleFactorTestValue = 2.0;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  await tester.pumpWidget(const MasarApp());
  await tester.pump(const Duration(milliseconds: 60));
  expect(tester.takeException(), isNull, reason: 'home screen at 200% text scale');
  await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'), 120,
    scrollable: find.byType(Scrollable).first);
  expectNoFlutterExceptionAt(tester, 'home Flow panel after scrolling at 200%');
final statusPill = find.byKey(const ValueKey<String>('timer-status-pill'));
final statusText = find.text('مساحتك للتركيز');
expect(statusPill, findsOneWidget);
expect(statusText, findsOneWidget);
final statusBounds = tester.getRect(statusPill);
final statusTextBounds = tester.getRect(statusText);
expect(statusTextBounds.left, greaterThanOrEqualTo(statusBounds.left));
expect(statusTextBounds.right, lessThanOrEqualTo(statusBounds.right));
expect(tester.renderObject<RenderParagraph>(statusText).didExceedMaxLines, isFalse,
  reason: 'status label must wrap within its pill at 200% text scale');
  await tester.ensureVisible(find.text('إدارة'));
  await tester.pumpAndSettle();
  expectNoFlutterExceptionAt(tester, 'home Flow management control at 200%');
  expect(tester.getRect(find.text('إدارة')).bottom, lessThanOrEqualTo(568));
  await tester.tap(find.text('إدارة'));
  await tester.pumpAndSettle();
  expect(find.text('خطة فلو اليومية'), findsOneWidget);
  expectNoFlutterExceptionAt(tester, 'Flow editor at 200% text scale');
  final startButton = find.byKey(const ValueKey<String>('flow-start-time'));
  final endButton = find.byKey(const ValueKey<String>('flow-end-time'));
  expect(startButton, findsOneWidget); expect(endButton, findsOneWidget);
  final startBounds = tester.getRect(startButton);
  final endBounds = tester.getRect(endButton);
  expect(startBounds.width, greaterThanOrEqualTo(250));
  expect(endBounds.width, greaterThanOrEqualTo(250));
  expect(endBounds.top, greaterThan(startBounds.bottom), reason: 'large-text Flow time buttons should stack vertically');
  await tester.enterText(find.byType(TextField).first, 'اختبار عملي');
  await tester.ensureVisible(find.text('إضافة إلى فلو'));
  await tester.tap(find.text('إضافة إلى فلو'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: 'add a Flow task at 200% text scale');
  expect(find.text('اختبار عملي'), findsNWidgets(2));
final editorTask = find.descendant(of: find.byType(BottomSheet).last, matching: find.text('اختبار عملي'));
await tester.scrollUntilVisible(editorTask, 80, scrollable: find.byType(Scrollable).last);
await tester.pumpAndSettle();
expect(editorTask.hitTestable(), findsOneWidget, reason: 'the added editor row should be visible and tappable after scrolling the modal sheet');
await tester.ensureVisible(find.text('تم').last);
await tester.tap(find.text('تم').last);
await tester.pumpAndSettle();
expect(find.text('اختبار عملي'), findsOneWidget, reason: 'the saved task should appear on the home plan after closing the editor');
await tester.ensureVisible(find.text('اختبار عملي'));
await tester.pumpAndSettle();
expect(find.text('اختبار عملي').hitTestable(), findsOneWidget, reason: 'the saved home-plan task should be visible and hit-testable after the modal closes');
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view.resetPhysicalSize();
  tester.view.resetDevicePixelRatio();
  tester.view.resetViewPadding();
});

testWidgets('Flow file export hands a JSON backup to the Android document picker', (tester) async {
addTearDown(() => tester.platformDispatcher.clearAllTestValues());
tester.view.devicePixelRatio = 1;
tester.view.physicalSize = const Size(360, 800);
tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
const task = FlowTask(title: 'نسخة قابلة للاستعادة', startMinute: 540, endMinute: 600,
subtasks: ['حفظ الخطوات'], completedSubtasks: [true], resumeNote: 'ابدأ من هنا');
final originalJson = jsonEncode([task.toJson()]);
fakeFlowData = originalJson;
await tester.pumpWidget(const MasarApp());
await tester.pump(const Duration(milliseconds: 80));
await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'), 120, scrollable: find.byType(Scrollable).first);
await tester.ensureVisible(find.text('إدارة'));
await tester.tap(find.text('إدارة'));
await tester.pumpAndSettle();
await tester.ensureVisible(find.text('حفظ كملف'));
await tester.tap(find.text('حفظ كملف'));
await tester.pumpAndSettle();
expect(exportedFlowFiles, [originalJson]);
expect(find.text('حُفظت نسخة فلو كملف JSON'), findsOneWidget);
expect(tester.takeException(), isNull);
await tester.pumpWidget(const SizedBox.shrink());
tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
});

testWidgets('Flow file import previews before replacement and allows undo', (tester) async {
addTearDown(() => tester.platformDispatcher.clearAllTestValues());
tester.view.devicePixelRatio = 1;
tester.view.physicalSize = const Size(360, 800);
tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
const original = FlowTask(title: 'الخطة الحالية', startMinute: 540, endMinute: 600,
subtasks: ['تمت'], completedSubtasks: [true], resumeNote: 'ملاحظة أصلية');
const imported = FlowTask(title: 'الخطة من الملف', startMinute: 620, endMinute: 680);
final originalJson = jsonEncode([original.toJson()]);
fakeFlowData = originalJson;
fakeFlowFileImport = jsonEncode([imported.toJson()]);
await tester.pumpWidget(const MasarApp());
await tester.pump(const Duration(milliseconds: 80));
await tester.scrollUntilVisible(find.text('فلو | خطة اليوم'), 120, scrollable: find.byType(Scrollable).first);
await tester.ensureVisible(find.text('إدارة'));
await tester.tap(find.text('إدارة'));
await tester.pumpAndSettle();
await tester.ensureVisible(find.text('استيراد ملف'));
await tester.tap(find.text('استيراد ملف'));
await tester.pumpAndSettle();
expect(find.text('مراجعة استيراد فلو'), findsOneWidget);
expect(savedFlowData, isEmpty, reason: 'choosing a file must not replace Flow before confirmation');
await tester.tap(find.text('استبدال الخطة'));
await tester.pumpAndSettle();
expect((jsonDecode(savedFlowData.last) as List).single['title'], 'الخطة من الملف');
expect(find.text('تراجع'), findsOneWidget);
await tester.tap(find.text('تراجع'));
await tester.pumpAndSettle();
final restored = (jsonDecode(savedFlowData.last) as List).single as Map;
expect(restored['title'], 'الخطة الحالية');
expect((restored['subtasks'] as List).single['done'], isTrue);
expect(restored['resumeNote'], 'ملاحظة أصلية');
expect(tester.takeException(), isNull);
await tester.pumpWidget(const SizedBox.shrink());
tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); tester.view.resetViewPadding();
});

test('Flow backups use Android document pickers without broad storage permissions', () async {
final activity = await File('android/app/src/main/java/org/masar/focus/MainActivity.java').readAsString();
final manifest = await File('android/app/src/main/AndroidManifest.xml').readAsString();
expect(activity, contains('Intent.ACTION_CREATE_DOCUMENT'));
expect(activity, contains('Intent.ACTION_OPEN_DOCUMENT'));
expect(activity, contains('FLOW_FILE_MAX_BYTES'));
expect(manifest, isNot(contains('READ_EXTERNAL_STORAGE')));
expect(manifest, isNot(contains('WRITE_EXTERNAL_STORAGE')));
});

test('Android timer service uses its declared special-use type', () async {
final manifest = await File('android/app/src/main/AndroidManifest.xml').readAsString();
expect(manifest, contains('android.permission.FOREGROUND_SERVICE_SPECIAL_USE'));
expect(manifest, contains('android:foregroundServiceType="specialUse"'));
expect(manifest, contains('android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE'));
expect(manifest, contains('User-started focus timer'));
expect(manifest, isNot(contains('FOREGROUND_SERVICE_MEDIA_PLAYBACK')));
final service = await File('android/app/src/main/java/org/masar/focus/SessionService.java').readAsString();
expect(service, contains('Build.VERSION.SDK_INT>=34'));
expect(service, contains('ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE'));
expect(service, isNot(contains('FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK')));
});

  testWidgets('fullscreen offers a clean shape-only mode and restores controls', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1; tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    await tester.pumpWidget(const MasarApp()); await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('الأزرار في مساحة آمنة فوق شريط النظام'), findsNothing);
    await tester.tap(find.byTooltip('عرض كامل')); await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('الشكل فقط')); await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('عودة'), findsNothing); expect(find.text('اضبط جلسة'), findsNothing);
    expect(find.byKey(const ValueKey<String>('shape-only-exit')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('shape-only-exit'))); await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('عودة'), findsOneWidget); expect(find.text('اضبط جلسة'), findsOneWidget);
    expect(tester.takeException(), isNull); await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Android reduced-motion setting disables screen and title transitions', (WidgetTester tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 80));
    final screenSwitcher = tester.widget<AnimatedSwitcher>(
      find.byKey(const ValueKey<String>('screen-transition')),
    );
    expect(screenSwitcher.duration, Duration.zero);
    expect(shouldReduceMotion(userPreference: false, systemPreference: true), isTrue);
    expect(accessibleMotionDuration(const Duration(milliseconds: 180),
      userPreference: false, systemPreference: true), Duration.zero);
    expect(accessibleMotionDuration(const Duration(milliseconds: 180),
      userPreference: true, systemPreference: false), Duration.zero);
    expect(tester.takeException(), isNull);
  });

  testWidgets('high contrast is saved and restored from Android preferences', (tester) async {
    addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey<String>('high-contrast-setting'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(highContrastSelection.value, isTrue);
    expect(fakeState['highContrast'], isTrue);
    expect(savedSettings.last['highContrast'], isTrue);
    expect(ink, const Color(0xFF101010));
    expect(muted, const Color(0xFF303030));
    expect(canvasColor, Colors.white);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 80));
    expect(highContrastSelection.value, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('five palettes and orbit options are available without peach', () {
    expect(masarPalettes, hasLength(5)); expect(shapeNames, hasLength(13));
    expect(shapeNames.skip(10).every((name) => name.contains('نقطة')), isTrue);
  });

  testWidgets('palette selection rebuilds themed surfaces and repaints the timer', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 60));
    final art = find.byKey(const ValueKey<String>('timer-art-inline'));
    final initial = tester.widget<CustomPaint>(art).painter as TimerShapePainter;
    expect(initial.paletteIndex, 0);
    final initialSurface = softSurfaceColor;
    paletteSelection.value = 2;
    await tester.pump();
    final changed = tester.widget<CustomPaint>(art).painter as TimerShapePainter;
    expect(changed.paletteIndex, 2);
    expect(changed.shouldRepaint(initial), isTrue);
    expect(softSurfaceColor, isNot(initialSurface));
    highContrastSelection.value = true;
    await tester.pump();
    final contrastPainter = tester.widget<CustomPaint>(art).painter as TimerShapePainter;
    expect(contrastPainter.highContrast, isTrue);
    expect(surfaceColor, Colors.white);
    expect(selectedSurfaceColor, const Color(0xFFECECEC));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });


  testWidgets('timer artwork advances smoothly while the digital clock updates once per second', (tester) async {
    addTearDown(() => tester.platformDispatcher.clearAllTestValues());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    fakeState = {'state': 1, 'left': 300000, 'total': 300000, 'task': 'قراءة',
      'visual': 0, 'sound': 0, 'tick': false, 'focus': false, 'interval': 0,
      'reduceMotion': false};

    await tester.pumpWidget(const MasarApp());
    await tester.pump(const Duration(milliseconds: 150));
    final art = find.byKey(const ValueKey<String>('timer-art-inline'));
    final firstProgress = (tester.widget<CustomPaint>(art).painter as TimerShapePainter).progress;
    expect(find.text('00:05:00'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 250));
    final nextProgress = (tester.widget<CustomPaint>(art).painter as TimerShapePainter).progress;
    expect(nextProgress, greaterThan(firstProgress), reason: 'the artwork should keep moving between digit changes');
    expect(find.text('00:05:00'), findsOneWidget, reason: 'digits should not rebuild on every animation frame');

    await tester.pump(const Duration(milliseconds: 850));
    final clockSwitcher = tester.widget<AnimatedSwitcher>(
      find.byKey(const ValueKey<String>('timer-clock-inline')),
    );
    expect((clockSwitcher.child as Text).data, '00:04:59');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
