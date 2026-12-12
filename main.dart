import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

bool requiresSecondExitConfirmation({required int level, required String action}) {
  if (action == 'emergency' || action == 'stay') return false;
  final safeLevel = level.clamp(0, 2).toInt();
  if (safeLevel == 1) return action == 'exit';
  if (safeLevel == 2) return action == 'exit' || action == 'pause';
  return false;
}

class MasarPalette {
  const MasarPalette({required this.ink, required this.canvas, required this.panel, required this.accent, required this.muted, required this.highlight, required this.gold, required this.sky});
  final Color ink, canvas, panel, accent, muted, highlight, gold, sky;
}
const masarPalettes = <MasarPalette>[
  MasarPalette(ink:Color(0xFF14202B),canvas:Color(0xFFF3F7F1),panel:Color(0xFFFFFFFF),accent:Color(0xFFB7F36B),muted:Color(0xFF455A4D),highlight:Color(0xFFB7F36B),gold:Color(0xFFF4BE65),sky:Color(0xFFDCECF3)),
  MasarPalette(ink:Color(0xFF18314A),canvas:Color(0xFFF0F7FC),panel:Color(0xFFFFFFFF),accent:Color(0xFF93D9F2),muted:Color(0xFF3B586B),highlight:Color(0xFF8BD9F4),gold:Color(0xFFFFCC75),sky:Color(0xFFD7ECF8)),
  MasarPalette(ink:Color(0xFF2F294A),canvas:Color(0xFFF5F2FC),panel:Color(0xFFFFFFFF),accent:Color(0xFFB7A4EB),muted:Color(0xFF554E69),highlight:Color(0xFFD4C9F8),gold:Color(0xFFF2D28D),sky:Color(0xFFE6E8FA)),
  MasarPalette(ink:Color(0xFF173E40),canvas:Color(0xFFF0F9F6),panel:Color(0xFFFFFFFF),accent:Color(0xFF86DAC5),muted:Color(0xFF375E59),highlight:Color(0xFFB1EBDD),gold:Color(0xFFF2D693),sky:Color(0xFFD4F0EC)),
  MasarPalette(ink:Color(0xFF3E3723),canvas:Color(0xFFFCF9EF),panel:Color(0xFFFFFFFF),accent:Color(0xFFE8CC75),muted:Color(0xFF635B3E),highlight:Color(0xFFF4E5A5),gold:Color(0xFFE5BC58),sky:Color(0xFFE9F1E6)),
];
final ValueNotifier<int> paletteSelection = ValueNotifier<int>(0);
final ValueNotifier<bool> highContrastSelection = ValueNotifier<bool>(false);
MasarPalette get activePalette => masarPalettes[paletteSelection.value.clamp(0, masarPalettes.length - 1).toInt()];
Color get ink => highContrastSelection.value ? const Color(0xFF101010) : activePalette.ink;
Color get canvasColor => highContrastSelection.value ? Colors.white : activePalette.canvas;
Color get panelColor => highContrastSelection.value ? Colors.white : activePalette.panel;
Color get mint => highContrastSelection.value ? const Color(0xFF155724) : activePalette.accent;
Color get muted => highContrastSelection.value ? const Color(0xFF303030) : activePalette.muted;
Color get surfaceColor => highContrastSelection.value ? Colors.white : activePalette.panel;
Color get subtleSurfaceColor => highContrastSelection.value ? const Color(0xFFF2F2F2) : Color.lerp(activePalette.panel, activePalette.canvas, .48)!;
Color get softSurfaceColor => highContrastSelection.value ? const Color(0xFFF7F7F7) : Color.lerp(activePalette.panel, activePalette.canvas, .68)!;
Color get selectedSurfaceColor => highContrastSelection.value ? const Color(0xFFECECEC) : Color.lerp(activePalette.panel, activePalette.accent, .22)!;
Color get outlineColor => highContrastSelection.value ? const Color(0xFF303030) : Color.lerp(activePalette.ink, activePalette.canvas, .78)!;
Color get selectedOutlineColor => highContrastSelection.value ? const Color(0xFF101010) : Color.lerp(activePalette.ink, activePalette.accent, .38)!;
const shapeNames = <String>[
  'دائرة التمدد', 'الشمعة', 'الامتلاء', 'الساعة الرملية', 'الشروق',
  'مكعبات', 'نمو النبات', 'الشفق القطبي', 'زهرة الوقت', 'النافذة',
  'نقطة المسار الدائري', 'نقطة المسار المربع', 'نقطة مسار اللانهاية',
];

String clock(int milliseconds) {
  final seconds = (math.max(0, milliseconds) + 999) ~/ 1000;
  final hours = (seconds ~/ 3600).toString().padLeft(2, '0');
  final minutes = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$rest';
}

int remainingAt(int anchorMilliseconds, int elapsedMilliseconds) =>
    math.max(0, anchorMilliseconds - math.max(0, elapsedMilliseconds)).toInt();

double progressOf(int totalMilliseconds, int leftMilliseconds) {
  if (totalMilliseconds <= 0) return 0;
  return (1 - math.max(0, leftMilliseconds) / totalMilliseconds)
      .clamp(0.0, 1.0)
      .toDouble();
}

double circleExpansionRadius(Size size, double progress) {
  final p = progress.clamp(0.0, 1.0).toDouble();
  final minRadius = (math.min(size.width, size.height) * .02).toDouble();
  final maxRadius = math.sqrt(size.width * size.width + size.height * size.height) * .5;
  return (minRadius + (maxRadius - minRadius) * p).clamp(minRadius, maxRadius).toDouble();
}

double visualProgressOf(double timerProgress, int speedIndex, bool reversed) {
  final p = timerProgress.clamp(0.0, 1.0).toDouble();
  final exponent = speedIndex == 0 ? 1.35 : (speedIndex == 2 ? 0.74 : 1.0);
  final eased = math.pow(p, exponent).toDouble().clamp(0.0, 1.0).toDouble();
  return reversed ? 1.0 - eased : eased;
}

bool shouldReduceMotion({required bool userPreference, required bool systemPreference}) =>
    userPreference || systemPreference;

Duration accessibleMotionDuration(Duration normal, {
  required bool userPreference,
  required bool systemPreference,
}) => shouldReduceMotion(userPreference: userPreference, systemPreference: systemPreference)
    ? Duration.zero : normal;

/// Three intentionally different, closed routes for the orbiting timer marker.
/// 11 is circular, 12 is a rounded square, and 13 is a two-lobed infinity route.
Path timerOrbitPath(int style, Size size) {
  final w = size.width;
  final h = size.height;
  final margin = math.min(w, h) * .11;
  final area = Rect.fromLTRB(margin, margin, w - margin, h - margin);
  final center = Offset(w / 2, h / 2);
  final path = Path();
  switch (style) {
    case 11:
      final radius = math.min(area.width, area.height) * .46;
      path.addOval(Rect.fromCircle(center: center, radius: radius));
      break;
    case 12:
      path.addRRect(RRect.fromRectAndRadius(
        area, Radius.circular(math.min(w, h) * .11)));
      break;
    case 13:
      final rx = area.width * .43;
      final ry = area.height * .36;
      path.moveTo(center.dx, center.dy);
      path.cubicTo(center.dx + rx * .55, center.dy - ry,
          center.dx + rx, center.dy - ry * .55, center.dx + rx, center.dy);
      path.cubicTo(center.dx + rx, center.dy + ry * .55,
          center.dx + rx * .55, center.dy + ry, center.dx, center.dy);
      path.cubicTo(center.dx - rx * .55, center.dy - ry,
          center.dx - rx, center.dy - ry * .55, center.dx - rx, center.dy);
      path.cubicTo(center.dx - rx, center.dy + ry * .55,
          center.dx - rx * .55, center.dy + ry, center.dx, center.dy);
      path.close();
      break;
  }
  return path;
}

/// Returns only the already-completed portion of a route; the unvisited part
/// remains a quiet neutral rail until the marker reaches it.
Path completedOrbitPath(Path route, double progress, {bool reverse = false}) {
  final metrics = route.computeMetrics().toList();
  if (metrics.isEmpty) return Path();
  final metric = metrics.first;
  final p = progress.clamp(0.0, 1.0).toDouble();
  if (p <= 0) return Path();
  if (p >= 1) return route;
  final start = reverse ? metric.length * (1 - p) : 0.0;
  final end = reverse ? metric.length : metric.length * p;
  return metric.extractPath(start, end);
}

class FlowTask {
  const FlowTask({required this.title, required this.startMinute, required this.endMinute,
    this.subtasks = const <String>[], this.completedSubtasks = const <bool>[], this.resumeNote = ''});
  final String title; final int startMinute; final int endMinute;
  final List<String> subtasks; final List<bool> completedSubtasks; final String resumeNote;
  bool isSubtaskComplete(int index) => index >= 0 && index < completedSubtasks.length && completedSubtasks[index];
  int get completedSubtaskCount => List<int>.generate(subtasks.length, (i) => i).where(isSubtaskComplete).length;
  FlowTask setSubtaskComplete(int index, bool value) {
    if (index < 0 || index >= subtasks.length) return this;
    final states = List<bool>.generate(subtasks.length, isSubtaskComplete);
    states[index] = value;
    return FlowTask(title: title, startMinute: startMinute, endMinute: endMinute,
      subtasks: subtasks, completedSubtasks: states, resumeNote: resumeNote);
  }
  Map<String, Object> toJson() => {'title': title, 'startMinute': startMinute, 'endMinute': endMinute,
    'subtasks': List<Map<String, Object>>.generate(subtasks.length, (i) => {'title': subtasks[i], 'done': isSubtaskComplete(i)}),
    'resumeNote': resumeNote};
  factory FlowTask.fromJson(Map<String, dynamic> json) {
    final titles = <String>[];
    final completed = <bool>[];
    final rawSteps = json['subtasks'] is List ? json['subtasks'] as List : const [];
    for (final raw in rawSteps.take(20)) {
      var title = '';
      var done = false;
      if (raw is String) {
        title = raw.trim();
      } else if (raw is Map) {
        final step = Map<String, dynamic>.from(raw);
        final rawTitle = step['title'] ?? step['text'];
        if (rawTitle is String) title = rawTitle.trim();
        done = step['done'] == true;
      }
      if (title.isNotEmpty) { titles.add(title); completed.add(done); }
    }
    return FlowTask(title: (json['title'] as String? ?? '').trim(),
      startMinute: (json['startMinute'] as num? ?? 0).toInt(),
      endMinute: (json['endMinute'] as num? ?? 0).toInt(),
      subtasks: titles, completedSubtasks: completed,
      resumeNote: (json['resumeNote'] as String? ?? '').trim());
  }
}
List<FlowTask> parseFlowImport(String text) {
  if (utf8.encode(text).length > 262144) throw const FormatException('حجم ملف فلو يتجاوز 256 كيلوبايت');
  final decoded = jsonDecode(text);
  if (decoded is! List || decoded.length > 50) throw const FormatException('يجب أن يحتوي الملف على 50 مهمة أو أقل');
  final tasks = <FlowTask>[];
  for (final entry in decoded) {
    if (entry is! Map) throw const FormatException('وجدت سجل مهمة غير صالح');
    final item = Map<String, dynamic>.from(entry);
    if (item['title'] is! String || item['startMinute'] is! num || item['endMinute'] is! num) {
      throw const FormatException('تأكد من اسم كل مهمة ووقتي البداية والنهاية');
    }
    final rawSteps = item['subtasks'];
    if (rawSteps != null && (rawSteps is! List || rawSteps.length > 20)) {
      throw const FormatException('يسمح حتى 20 خطوة لكل مهمة');
    }
    if (item['resumeNote'] != null && item['resumeNote'] is! String) {
      throw const FormatException('ملاحظة المهمة غير صالحة');
    }
    for (final step in rawSteps ?? const []) {
      if (step is String) {
        if (step.trim().isEmpty) throw const FormatException('احذف الخطوات الفارغة من الملف');
      } else if (step is Map) {
        final data = Map<String, dynamic>.from(step);
        final title = data['title'] ?? data['text'];
        if (title is! String || title.trim().isEmpty || (data['done'] != null && data['done'] is! bool)) {
          throw const FormatException('إحدى الخطوات أو حالتها غير صالحة');
        }
      } else {
        throw const FormatException('نوع إحدى الخطوات غير مدعوم');
      }
    }
    tasks.add(FlowTask.fromJson(item));
  }
  if (!validFlowTasks(tasks)) throw const FormatException('الملف غير صالح أو أوقات المهام متداخلة');
  return tasks;
}
int recommendedDuration(List<int> history) {
  final recent = history.where((v)=>v>=1 && v<=1440).toList();
  if (recent.isEmpty) return 0;
  final sample = recent.length > 5 ? recent.sublist(recent.length-5) : recent;
  return (sample.reduce((a,b)=>a+b) / sample.length).round().clamp(1, 180).toInt();
}
const weekdayNames = <String>['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'];
class FlowSnapshot {
  const FlowSnapshot({this.previous, this.current, this.next});
  final FlowTask? previous; final FlowTask? current; final FlowTask? next;
}
FlowSnapshot resolveFlow(List<FlowTask> tasks, int minuteOfDay) {
  final ordered = [...tasks]..sort((a,b) => a.startMinute.compareTo(b.startMinute));
  final i = ordered.indexWhere((t) => minuteOfDay >= t.startMinute && minuteOfDay < t.endMinute);
  final prev = i >= 0 ? i-1 : ordered.lastIndexWhere((t) => t.endMinute <= minuteOfDay);
  final next = i >= 0 ? (i+1 < ordered.length ? i+1 : -1) : ordered.indexWhere((t) => t.startMinute > minuteOfDay);
  return FlowSnapshot(previous: prev >= 0 ? ordered[prev] : null, current: i >= 0 ? ordered[i] : null, next: next >= 0 ? ordered[next] : null);
}
bool validFlowTasks(List<FlowTask> tasks) {
  final x=[...tasks]..sort((a,b)=>a.startMinute.compareTo(b.startMinute));
  for(final t in x){if(t.title.trim().isEmpty||t.startMinute<0||t.startMinute>=1440||t.endMinute<=t.startMinute||t.endMinute>1440)return false;}
  for(var i=1;i<x.length;i++){if(x[i-1].endMinute>x[i].startMinute)return false;}
  return true;
}

const Duration flowBreakSnoozeDelay = Duration(minutes: 5);

DateTime flowBreakSnoozeDueAt(DateTime now) => now.add(flowBreakSnoozeDelay);

bool flowBreakSnoozeIsDue({
  required DateTime dueAt,
  required DateTime now,
  required bool appResumed,
  required bool sessionCompleted,
}) => appResumed && sessionCompleted && !now.isBefore(dueAt);

class FlowBreakSuggestion {
  const FlowBreakSuggestion({required this.minutes, this.nextTask});
  final int minutes;
  final FlowTask? nextTask;
}

/// Suggests a break that fits before the next scheduled Flow task only when
/// the completed focus task uniquely matches a task in today's valid plan.
/// Otherwise it preserves the user's configured break without guessing.
FlowBreakSuggestion? proposeFlowBreak({
  required List<FlowTask> tasks,
  required String focusedTaskTitle,
  required int minuteOfDay,
  required int preferredMinutes,
}) {
  if (preferredMinutes <= 0) return null;
  final preferred = preferredMinutes.clamp(1, 180).toInt();
  final ordered = [...tasks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  if (!validFlowTasks(ordered)) return FlowBreakSuggestion(minutes: preferred);
  final title = focusedTaskTitle.trim();
  final matching = <int>[];
  for (var i = 0; i < ordered.length; i++) {
    if (ordered[i].title.trim() == title && title.isNotEmpty) matching.add(i);
  }
  if (matching.length != 1) return FlowBreakSuggestion(minutes: preferred);
  FlowTask? nextTask;
  for (var i = matching.single + 1; i < ordered.length; i++) {
    if (ordered[i].startMinute > minuteOfDay) {
      nextTask = ordered[i];
      break;
    }
  }
  if (nextTask == null) return FlowBreakSuggestion(minutes: preferred);
  final availableMinutes = nextTask.startMinute - minuteOfDay;
  if (availableMinutes < 1) return FlowBreakSuggestion(minutes: preferred);
  return FlowBreakSuggestion(
    minutes: math.min(preferred, availableMinutes).toInt(),
    nextTask: nextTask,
  );
}

/// Builds a local, reviewable delay proposal without changing the saved plan.
/// The selected task and every later task shift equally, preserving durations,
/// gaps, subtasks, completion states, and resume notes.
List<FlowTask> proposeFlowReschedule(List<FlowTask> tasks, int startIndex, int delayMinutes) {
  final ordered = [...tasks]..sort((a,b)=>a.startMinute.compareTo(b.startMinute));
  if (!validFlowTasks(ordered)) throw const FormatException('خطة فلو الحالية غير صالحة');
  if (startIndex < 0 || startIndex >= ordered.length) throw const FormatException('اختر مهمة صحيحة لبدء التأخير');
  if (delayMinutes < 1 || delayMinutes > 720) throw const FormatException('اختر تأخيرًا من دقيقة إلى 720 دقيقة');
  final shifted = <FlowTask>[];
  for (var i = 0; i < ordered.length; i++) {
    final task = ordered[i];
    final offset = i < startIndex ? 0 : delayMinutes;
    shifted.add(FlowTask(title: task.title, startMinute: task.startMinute + offset,
      endMinute: task.endMinute + offset, subtasks: task.subtasks,
      completedSubtasks: task.completedSubtasks, resumeNote: task.resumeNote));
  }
  if (!validFlowTasks(shifted)) throw const FormatException('لا تتسع الخطة لبقية اليوم بعد هذا التأخير؛ قلّل المدة أو اختر مهمة أبكر');
  return shifted;
}
String focusSuggestionLabel(int minutes, int sampleCount) {
  if (minutes <= 0) return '';
  final count = sampleCount.clamp(0, 5).toInt();
  if (count == 0) return 'اقتراح من جلساتك: $minutes دقيقة';
  final sample = count == 1
      ? 'جلسة مكتملة واحدة'
      : count == 2
          ? 'جلستين مكتملتين'
          : '$count جلسات مكتملة';
  return 'متوسط مدة التركيز: $minutes دقيقة (من $sample)';
}

String formatFlowMinute(int m) => '${(m~/60).toString().padLeft(2,'0')}:${(m%60).toString().padLeft(2,'0')}';

int remainingFlowMinutes(FlowTask task, int minuteOfDay) =>
    (task.endMinute - minuteOfDay).clamp(0, 1440).toInt();

String firstIncompleteFlowStep(FlowTask task) {
  for (var index = 0; index < task.subtasks.length; index++) {
    if (!task.isSubtaskComplete(index)) return task.subtasks[index];
  }
  return '';
}

void main() => runApp(const MasarApp());

class MasarApp extends StatelessWidget {
  const MasarApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: paletteSelection,
    builder: (context, themeIndex, _) => ValueListenableBuilder<bool>(
      valueListenable: highContrastSelection,
      builder: (context, highContrast, _) => MaterialApp(
        title: 'Masar', debugShowCheckedModeBanner: false,
        locale: const Locale('ar'), supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: highContrast ? const Color(0xFF155724) : activePalette.accent,
            brightness: Brightness.light),
          scaffoldBackgroundColor: canvasColor, fontFamily: 'sans-serif',
          textTheme: TextTheme(bodyMedium: TextStyle(color: ink), titleMedium: TextStyle(color: ink, fontWeight: FontWeight.w700))),
        home: const HomeScreen(),
      ),
    ),
  );
}

class _FlowDelayDialog extends StatefulWidget {
  const _FlowDelayDialog({required this.tasks});
  final List<FlowTask> tasks;

  @override
  State<_FlowDelayDialog> createState() => _FlowDelayDialogState();
}

class _FlowDelayDialogState extends State<_FlowDelayDialog> {
  final TextEditingController _delayController = TextEditingController(text: '15');
  int _fromIndex = 0;
  String? _inputError;

  @override
  void dispose() {
    _delayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('اقتراح إعادة جدولة فلو'),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('اختر المهمة التي يبدأ عندها التأخير. ستبقى الخطة كما هي حتى تراجع التغيير وتطبقه.'),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(key: const ValueKey<String>('flow-delay-task-picker'), value: _fromIndex, isExpanded: true,
        decoration: const InputDecoration(labelText: 'ابدأ من هذه المهمة'),
        items: List<DropdownMenuItem<int>>.generate(widget.tasks.length, (i) => DropdownMenuItem<int>(
          value: i, child: Text(widget.tasks[i].title, maxLines: 1, overflow: TextOverflow.ellipsis))),
        onChanged: (value) { if (value != null) setState(() => _fromIndex = value); }),
      const SizedBox(height: 8),
      TextField(key: const ValueKey<String>('flow-delay-minutes'), controller: _delayController,
        keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(labelText: 'مدة التأخير بالدقائق', helperText: 'من 1 إلى 720 دقيقة')),
      if (_inputError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_inputError!, style: const TextStyle(color: Colors.red))),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: () {
        final minutes = int.tryParse(_delayController.text);
        if (minutes == null || minutes < 1 || minutes > 720) {
          setState(() => _inputError = 'أدخل مدة صحيحة من 1 إلى 720 دقيقة');
          return;
        }
        Navigator.pop(context, (_fromIndex, minutes));
      }, child: const Text('مراجعة الاقتراح')),
    ],
  );
}

class _FlowImportDialog extends StatefulWidget {
  const _FlowImportDialog();
  @override
  State<_FlowImportDialog> createState() => _FlowImportDialogState();
}

class _FlowImportDialogState extends State<_FlowImportDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('استيراد فلو'),
        content: TextField(
          key: const ValueKey<String>('flow-import-json'),
          controller: _controller,
          maxLines: 7,
          decoration: const InputDecoration(hintText: 'ألصق JSON المُصدّر من Masar'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: const Text('مراجعة الاستيراد'),
          ),
        ],
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _bridge = MethodChannel('org.masar.focus/session');
  final _task = TextEditingController();
  final _minutes = TextEditingController(text: '50');
  final _interval = TextEditingController(text: '0');
  final _flowTitle = TextEditingController();
  final _flowSubtasks = TextEditingController();
  final _flowResumeNote = TextEditingController();
  final _firstStep = TextEditingController();
  final _sessionResumeNote = TextEditingController();
  final _breakMinutesController = TextEditingController(text: '0');
  Timer? _completionSync;
  Timer? _flowTimer;
  Timer? _breakSnoozeTimer;
  DateTime? _breakSnoozeDue;
  List<FlowTask> _flowTasks = [];
  DateTime _flowNow = DateTime.now();
  bool _fullScreen = false;
  bool _shapeOnly = false;
  final Stopwatch _syncElapsed = Stopwatch();
  int get _liveLeft => _state == 1 ? remainingAt(_left, _syncElapsed.elapsedMilliseconds) : _left;
  bool _loaded = false;
  bool _syncing = false;
  bool _syncAgain = false;
  int _state = 0;
  int _left = 0;
  int _total = 0;
  int _visual = 0;
  int _sound = 0;
  int _themeIndex = 0, _visualSpeed = 1, _startTone = 0, _endTone = 1;
  bool _reverseVisual = false, _reduceMotion = false, _haptic = true;
  bool _highContrast = false;
  bool _tick = false;
  bool _focus = false;
  int _focusExitLevel = 0;
  bool _ambientSound = false;
  bool _interruptionActive = false;
  bool _breakPromptShown = false;
  int _breakMinutes = 0;
  int _suggestedMinutes = 0;
  int _suggestionSampleCount = 0;
  int _interruptionCount = 0;
  int _templateWeekday = DateTime.now().weekday;
  String _activeTask = '';
  String _activeFirstStep = '';
  String _activeResumeNote = '';
  bool _consumingWidgetStart = false;
  bool _hasLocalFlowBackup = false;

  @override
  void initState() {
    super.initState();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    ));
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeHome());
    _flowTimer=Timer.periodic(const Duration(seconds:1), (_) => _refreshFlow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) { unawaited(_refreshHomeAfterResume()); _refreshFlow(); }
  }

  Future<void> _initializeHome() async {
    await _syncFromEngine();
    await _loadFlowTasks();
    await _consumeWidgetStart();
  }

  Future<void> _refreshHomeAfterResume() async {
    await _syncFromEngine();
    await _loadFlowTasks();
    await _consumeWidgetStart();
    _maybeShowSnoozedBreak();
  }

  Future<void> _refreshLocalFlowBackupStatus() async {
    try {
      final available = await _bridge.invokeMethod<bool>('flowBackupAvailable');
      if (mounted) setState(() => _hasLocalFlowBackup = available ?? false);
    } on PlatformException {
      if (mounted) setState(() => _hasLocalFlowBackup = false);
    } on MissingPluginException {
      if (mounted) setState(() => _hasLocalFlowBackup = false);
    }
  }

  Future<void> _loadFlowTasks() async {
    try {
      final raw=await _bridge.invokeMethod<String>('flowList'); final decoded=jsonDecode(raw??'[]');
      if(!mounted||decoded is! List)return;
      final tasks=decoded.whereType<Map>().map((e)=>FlowTask.fromJson(Map<String,dynamic>.from(e))).toList();
      if(validFlowTasks(tasks))setState(()=>_flowTasks=tasks);
      await _refreshLocalFlowBackupStatus();
    } on PlatformException { if(mounted)_showMessage('تعذر تحميل مهام فلو المحفوظة'); }
      on MissingPluginException { if(mounted)_showMessage('حدّث التطبيق لاستخدام فلو'); }
      on FormatException { if(mounted)setState(()=>_flowTasks=[]); }
  }
  Future<void> _consumeWidgetStart() async {
    if (_consumingWidgetStart || !mounted) return;
    _consumingWidgetStart = true;
    try {
      final request = await _bridge.invokeMapMethod<String, dynamic>('widgetPendingStart');
      if (!mounted || request == null) return;
      final title = request['task'] as String? ?? '';
      final startMinute = request['startMinute'] as int? ?? -1;
      final endMinute = request['endMinute'] as int? ?? -1;
      final now = DateTime.now();
      final minuteOfDay = now.hour * 60 + now.minute;
      FlowTask? currentTask;
      for (final task in _flowTasks) {
        if (task.title == title && task.startMinute == startMinute && task.endMinute == endMinute &&
            minuteOfDay >= task.startMinute && minuteOfDay < task.endMinute) {
          currentTask = task;
          break;
        }
      }
      if (currentTask == null) {
        _showMessage('تغيّرت الخطة أو انتهى وقت المهمة؛ افتح فلو لاختيار المهمة الحالية');
        return;
      }
      final state = await _bridge.invokeMapMethod<String, dynamic>('state');
      if (!mounted) return;
      if ((state?['state'] as int? ?? 0) != 0) {
        _showMessage('هناك جلسة مفتوحة بالفعل؛ لم أستبدلها');
        await _syncFromEngine();
        return;
      }
      final minutes = remainingFlowMinutes(currentTask, minuteOfDay);
      if (minutes < 1) return;
      await _bridge.invokeMethod<void>('start', {
        'task': currentTask.title,
        'minutes': minutes,
        'firstStep': firstIncompleteFlowStep(currentTask),
        'resumeNote': currentTask.resumeNote,
      });
      if (!mounted) return;
      await _syncFromEngine();
      if (mounted) _showMessage('بدأت جلسة فلو: ${currentTask.title}');
    } on PlatformException catch (error) {
      if (mounted) _showMessage('تعذر بدء جلسة فلو: ${error.message ?? 'خطأ غير معروف'}');
    } on MissingPluginException {
      if (mounted) _showMessage('حدّث التطبيق لتشغيل جلسة من الويدجت');
    } finally {
      _consumingWidgetStart = false;
    }
  }

  Future<bool> _saveFlowTasks(List<FlowTask> tasks) async {
    try {
      await _bridge.invokeMethod<void>('flowSave', {'json': jsonEncode(tasks.map((t) => t.toJson()).toList())});
      if (mounted) setState(() => _flowTasks = [...tasks]);
      await _refreshLocalFlowBackupStatus();
      return true;
    } on PlatformException {
      if (mounted) _showMessage('تعذر حفظ خطة فلو على هذا الجهاز');
      return false;
    } on MissingPluginException {
      if (mounted) _showMessage('حدّث التطبيق لاستخدام فلو');
      return false;
    }
  }
  void _refreshFlow(){if(mounted)setState(()=>_flowNow=DateTime.now());}
  Future<void> _saveWeeklyTemplate(int weekday) async {
    if (_flowTasks.isEmpty) { _showMessage('أضف مهمة قبل حفظ القالب'); return; }
    await _bridge.invokeMethod<void>('flowTemplateSave', {'weekday':weekday, 'json':jsonEncode(_flowTasks.map((t)=>t.toJson()).toList())});
    if (mounted) _showMessage('حُفظ قالب ${weekdayNames[weekday-1]}');
  }
  Future<void> _applyWeeklyTemplate(int weekday) async {
    final raw = await _bridge.invokeMethod<String>('flowTemplateLoad', {'weekday':weekday});
    if (raw == null || raw.isEmpty) { _showMessage('لا يوجد قالب محفوظ لهذا اليوم'); return; }
    try {
      final data=jsonDecode(raw) as List;
      final tasks=data.whereType<Map>().map((e)=>FlowTask.fromJson(Map<String,dynamic>.from(e))).toList();
      if (!validFlowTasks(tasks)) { _showMessage('القالب غير صالح أو يحتوي على تداخل'); return; }
      await _saveFlowTasks(tasks);
      _showMessage('طُبق قالب ${weekdayNames[weekday-1]}');
    } on FormatException { _showMessage('تعذر قراءة القالب'); }
  }
  Future<void> _importFlowText(String text, {bool fromLocalBackup = false}) async {
    late final List<FlowTask> tasks;
    try {
      tasks = parseFlowImport(text);
    } on FormatException catch (error) {
      _showMessage(error.message.toString());
      return;
    } on Object {
      _showMessage('تعذر استيراد البيانات؛ تحقق من JSON');
      return;
    }
    final stepCount = tasks.fold<int>(0, (sum, task) => sum + task.subtasks.length);
    final replace = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(fromLocalBackup ? 'مراجعة استعادة نسخة فلو' : 'مراجعة استيراد فلو'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(fromLocalBackup
                  ? 'النسخة المحلية تحتوي على ${tasks.length} مهمة و$stepCount خطوة. سيُستبدل الجدول الحالي الذي يحتوي على ${_flowTasks.length} مهمة بعد التأكيد.'
                  : 'الملف يحتوي على ${tasks.length} مهمة و$stepCount خطوة. سيُستبدل الجدول الحالي الذي يحتوي على ${_flowTasks.length} مهمة بعد التأكيد.'),
              if (fromLocalBackup) ...[
                const SizedBox(height: 10),
                const Text('معاينة الخطة السابقة', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                ...List<Widget>.generate(tasks.length, (index) {
                  final task = tasks[index];
                  final stepSummary = task.subtasks.isEmpty
                      ? 'بلا خطوات فرعية'
                      : '${task.completedSubtaskCount}/${task.subtasks.length} خطوات مكتملة';
                  return Container(
                    key: ValueKey<String>('flow-restore-preview-task-$index'),
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: softSurfaceColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: outlineColor.withAlpha(55)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(task.title, textAlign: TextAlign.right,
                            style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 3),
                        Text('${formatFlowMinute(task.startMinute)} – ${formatFlowMinute(task.endMinute)} · $stepSummary',
                            textAlign: TextAlign.right, style: TextStyle(color: muted, fontSize: 12)),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(fromLocalBackup ? 'استعادة النسخة' : 'استبدال الخطة')),
      ],
    ));
    if (replace != true || !mounted) return;
    final previous = [..._flowTasks];
    final saved = await _saveFlowTasks(tasks);
    if (!saved || !mounted) return;
    await Navigator.of(context).maybePop();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(fromLocalBackup ? 'استُعيدت الخطة السابقة (${tasks.length} مهمة)' : 'تم استيراد ${tasks.length} مهمة إلى فلو'),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(label: 'تراجع', onPressed: () { unawaited(_saveFlowTasks(previous).then<void>((_) {})); }),
    ));
  }
  Future<void> _openFlowImport() async {
final text = await showDialog<String>(
context: context,
builder: (_) => const _FlowImportDialog(),
);
if (text != null && mounted) await _importFlowText(text);
}

  Future<void> _exportFlowFile() async {
    try {
      final json = jsonEncode(_flowTasks.map((task) => task.toJson()).toList());
      final saved = await _bridge.invokeMethod<bool>('flowExportFile', {'json': json});
      if (!mounted) return;
      if (saved != true) { _showMessage('أُلغي حفظ نسخة فلو'); return; }
      await Navigator.of(context).maybePop();
      if (mounted) _showMessage('حُفظت نسخة فلو كملف JSON');
    } on PlatformException catch (error) {
      if (mounted) _showMessage('تعذر حفظ نسخة فلو: ${error.message ?? 'خطأ غير معروف'}');
    } on MissingPluginException {
      if (mounted) _showMessage('حدّث التطبيق لحفظ نسخة فلو كملف');
    }
  }

  Future<void> _restoreLocalFlowBackup() async {
    try {
      final backup = await _bridge.invokeMethod<String>('flowBackupLoad');
      if (!mounted) return;
      if (backup == null) {
        setState(() => _hasLocalFlowBackup = false);
        _showMessage('لا توجد خطة سابقة محفوظة');
        return;
      }
      await _importFlowText(backup, fromLocalBackup: true);
    } on PlatformException catch (error) {
      if (mounted) _showMessage('تعذر استعادة نسخة فلو: ${error.message ?? 'خطأ غير معروف'}');
    } on MissingPluginException {
      if (mounted) _showMessage('حدّث التطبيق لاستعادة نسخة فلو');
    }
  }

  Future<void> _importFlowFile() async {
    try {
      final json = await _bridge.invokeMethod<String>('flowImportFile');
      if (json != null && mounted) await _importFlowText(json);
    } on PlatformException catch (error) {
      if (mounted) _showMessage('تعذر فتح ملف فلو: ${error.message ?? 'خطأ غير معروف'}');
    } on MissingPluginException {
      if (mounted) _showMessage('حدّث التطبيق لاستيراد ملف فلو');
    }
  }

Future<void> _openReschedule() async {
    final original = [..._flowTasks]..sort((a,b)=>a.startMinute.compareTo(b.startMinute));
    if (original.isEmpty) { _showMessage('أضف مهامًا إلى فلو أولًا'); return; }
    final choice = await showDialog<(int, int)>(
      context: context,
      builder: (dialogContext) => _FlowDelayDialog(tasks: original),
    );
    if (choice == null || !mounted) return;
    late final List<FlowTask> proposed;
    try { proposed = proposeFlowReschedule(original, choice.$1, choice.$2); }
    on FormatException catch (error) { _showMessage(error.message.toString()); return; }
    final firstChanged = choice.$1;
    final apply = await showDialog<bool>(context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('راجع الخطة قبل تطبيقها'),
        content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('ستتأخر ${proposed.length - firstChanged} مهمة بمقدار ${choice.$2} دقيقة. المدد والفواصل والخطوات المكتملة ستبقى محفوظة.'),
            const SizedBox(height: 8),
            ...List<Widget>.generate(proposed.length - firstChanged, (offset) {
              final index = firstChanged + offset; final before = original[index]; final after = proposed[index];
              return ListTile(dense: true, contentPadding: EdgeInsets.zero,
                title: Text(before.title, textAlign: TextAlign.right),
                subtitle: Text('قبل: ${formatFlowMinute(before.startMinute)}–${formatFlowMinute(before.endMinute)}\nبعد: ${formatFlowMinute(after.startMinute)}–${formatFlowMinute(after.endMinute)}', textAlign: TextAlign.right));
            }),
          ],
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(key: const ValueKey<String>('flow-reschedule-confirm'), onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تطبيق التعديل')),
        ],
      ),
    );
    if (apply != true || !mounted) return;
    final saved = await _saveFlowTasks(proposed);
    if (!saved || !mounted) return;
    // The Flow editor is a modal sheet. Close it so the undo action is not hidden behind it.
    await Navigator.of(context).maybePop();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('تم تعديل ${proposed.length - firstChanged} مهمة في فلو'), duration: const Duration(seconds: 8),
      action: SnackBarAction(label: 'تراجع', onPressed: () { unawaited(_saveFlowTasks(original).then<void>((_) {})); }),
    ));
  }

  Future<void> _openFlowEditor() async {
    final controller = _flowTitle;
    controller.clear();
    _flowSubtasks.clear(); _flowResumeNote.clear();
    var start=TimeOfDay.now();
    if(start.hour*60+start.minute>=1380)start=const TimeOfDay(hour:22,minute:0);
    var end=TimeOfDay(hour:start.hour+1,minute:start.minute);
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,backgroundColor:Colors.transparent,
      builder:(sc)=>StatefulBuilder(builder:(sc,refresh)=>SafeArea(child:Container(
        constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(sc).height*.88),
        decoration:BoxDecoration(color:surfaceColor,borderRadius:BorderRadius.vertical(top:Radius.circular(28))),
        child:Material(color:surfaceColor,
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(28))),
          clipBehavior:Clip.antiAlias,
          child:SingleChildScrollView(padding:EdgeInsets.fromLTRB(20,18,20,20+MediaQuery.viewInsetsOf(sc).bottom),
          child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('خطة فلو اليومية',textAlign:TextAlign.right,style:TextStyle(fontSize:22,fontWeight:FontWeight.w800,color:ink)),
            const SizedBox(height:5),Text('أضف مهامًا بوقت بداية ونهاية، من دون تداخل.',textAlign:TextAlign.right,style:TextStyle(color:muted,fontSize:13)),
            const SizedBox(height:14),TextField(controller:controller,decoration:_inputDecoration('اسم المهمة',Icons.task_alt_rounded)),
            const SizedBox(height:8),TextField(controller:_flowSubtasks,maxLines:2,decoration:_inputDecoration('خطوات فرعية، كل خطوة في سطر',Icons.checklist_rounded)),
            const SizedBox(height:8),TextField(controller:_flowResumeNote,maxLines:2,decoration:_inputDecoration('ملاحظة للعودة لهذه المهمة',Icons.bookmark_outline_rounded)),
            LayoutBuilder(builder:(context,constraints) {
              final stacked = constraints.maxWidth < 380 ||
                  MediaQuery.textScalerOf(context).scale(12) >= 18;
              final from = OutlinedButton(
                key: const ValueKey<String>('flow-start-time'),
                onPressed:()async{final v=await showTimePicker(context:sc,initialTime:start);if(v!=null)refresh(()=>start=v);},
                child:Text('من ${formatFlowMinute(start.hour*60+start.minute)}'));
              final to = OutlinedButton(
                key: const ValueKey<String>('flow-end-time'),
                onPressed:()async{final v=await showTimePicker(context:sc,initialTime:end);if(v!=null)refresh(()=>end=v);},
                child:Text('إلى ${formatFlowMinute(end.hour*60+end.minute)}'));
              if (stacked) {
                return Column(crossAxisAlignment:CrossAxisAlignment.stretch,
                  children:[from,const SizedBox(height:6),to]);
              }
              return Row(children:[Expanded(child:from),const SizedBox(width:8),Expanded(child:to)]);
            }),
            FilledButton(onPressed:()async{
              final title=controller.text.trim();final task=FlowTask(title:title,startMinute:start.hour*60+start.minute,endMinute:end.hour*60+end.minute,subtasks:_flowSubtasks.text.split('\n').map((s)=>s.trim()).where((s)=>s.isNotEmpty).take(20).toList(),resumeNote:_flowResumeNote.text.trim());
              final updated=[..._flowTasks,task]..sort((a,b)=>a.startMinute.compareTo(b.startMinute));
              if(title.isEmpty){_showMessage('اكتب اسم المهمة أولًا');return;}
              if(!validFlowTasks(updated)){_showMessage('تحقق من الوقت: النهاية بعد البداية، ومن دون تداخل');return;}
              await _saveFlowTasks(updated);controller.clear();_flowSubtasks.clear();_flowResumeNote.clear();if(sc.mounted)refresh((){});
            },child:Text('إضافة إلى فلو', textAlign: TextAlign.center, softWrap: true),style:FilledButton.styleFrom(backgroundColor:ink,foregroundColor:Colors.white)),
            if(_flowTasks.isEmpty)Padding(padding:EdgeInsets.all(14),child:Text('لم تضف مهامًا لهذا اليوم بعد',textAlign:TextAlign.center,style:TextStyle(color:muted)))
            else ..._flowTasks.asMap().entries.map((e)=>Column(
              crossAxisAlignment:CrossAxisAlignment.stretch,
              children:[
                ListTile(contentPadding:EdgeInsets.zero,
                  title:Text(e.value.title,textAlign:TextAlign.right),subtitle:Text('${formatFlowMinute(e.value.startMinute)} – ${formatFlowMinute(e.value.endMinute)}',textAlign:TextAlign.right),
                  leading:IconButton(tooltip:'حذف المهمة',icon:Icon(Icons.delete_outline_rounded),onPressed:()async{final list=[..._flowTasks]..removeAt(e.key);await _saveFlowTasks(list);if(sc.mounted)refresh((){});})),
                if(e.value.subtasks.isNotEmpty) Padding(padding:const EdgeInsetsDirectional.only(start:12),child:Column(
                  children:List<Widget>.generate(e.value.subtasks.length,(index)=>CheckboxListTile(
                    key:ValueKey<String>('flow-step-check-${e.key}-$index'),
                    value:e.value.isSubtaskComplete(index),dense:true,visualDensity:VisualDensity.compact,
                    controlAffinity:ListTileControlAffinity.leading,contentPadding:EdgeInsets.zero,
                    title:Text(e.value.subtasks[index],textAlign:TextAlign.right),
                    onChanged:(value)async{final list=[..._flowTasks];list[e.key]=e.value.setSubtaskComplete(index,value??false);await _saveFlowTasks(list);if(sc.mounted)refresh((){});},
                  )),
                )),
              ],
            )),
            OutlinedButton.icon(key: const ValueKey<String>('flow-reschedule'), onPressed: _openReschedule,
               icon: const Icon(Icons.schedule_send_rounded), label: const Text('اقتراح إعادة الجدولة')),
             DropdownButton<int>(value:_templateWeekday,isExpanded:true,items:List.generate(7,(i)=>DropdownMenuItem(value:i+1,child:Text('قالب ${weekdayNames[i]}'))),onChanged:(v){if(v!=null)refresh(()=>_templateWeekday=v);}),
            Wrap(spacing:6,runSpacing:4,children:[
              OutlinedButton.icon(onPressed:()=>_saveWeeklyTemplate(_templateWeekday),icon:Icon(Icons.save_outlined),label:Text('حفظ قالب اليوم')),
              OutlinedButton.icon(onPressed:()=>_applyWeeklyTemplate(_templateWeekday),icon:Icon(Icons.event_repeat_rounded),label:Text('تطبيق القالب')),
              OutlinedButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:jsonEncode(_flowTasks.map((t)=>t.toJson()).toList())));if(mounted)_showMessage('نُسخت خطة فلو كـ JSON');},icon:Icon(Icons.copy_rounded),label:Text('تصدير')),
              OutlinedButton.icon(onPressed:_openFlowImport,icon:Icon(Icons.file_download_outlined),label:Text('استيراد')),
              OutlinedButton.icon(onPressed:_exportFlowFile,icon:Icon(Icons.save_alt_rounded),label:Text('حفظ كملف')),
               OutlinedButton.icon(key: const ValueKey<String>('flow-restore-previous'), onPressed: _hasLocalFlowBackup ? _restoreLocalFlowBackup : null, icon: const Icon(Icons.restore_rounded), label: const Text('استعادة الخطة السابقة')) ,
              OutlinedButton.icon(onPressed:_importFlowFile,icon:Icon(Icons.folder_open_rounded),label:Text('استيراد ملف')),
            ]),
            TextButton(onPressed:()=>Navigator.of(sc).pop(),child:Text('تم')),
          ])))))));
  }

  Future<void> _syncFromEngine() async {
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      final data = await _bridge.invokeMapMethod<String, dynamic>('state');
      if (!mounted || data == null) return;
      final nextState = data['state'] as int? ?? 0;
      final nextLeft = data['left'] as int? ?? 0;
      final nextTotal = data['total'] as int? ?? 0;
      final previousState = _state;
      _syncElapsed..stop()..reset();
      if (nextState == 1) _syncElapsed.start();
      setState(() {
        _state = nextState;
        _left = nextLeft;
        _total = nextTotal;
        _activeTask = data['task'] as String? ?? '';
        _activeFirstStep = data['firstStep'] as String? ?? '';
        _activeResumeNote = data['resumeNote'] as String? ?? '';
        _interruptionActive = data['interruptionActive'] as bool? ?? false;
        _interruptionCount = data['interruptionCount'] as int? ?? 0;
        _breakMinutes = data['breakMinutes'] as int? ?? _breakMinutes;
        _suggestedMinutes = data['suggestedMinutes'] as int? ?? 0;
        _suggestionSampleCount = (data['suggestionSampleCount'] as int? ?? 0).clamp(0, 5).toInt();
        if (!_loaded) {
          _visual = (data['visual'] as int? ?? 0).clamp(0, 13).toInt();
          _sound = (data['sound'] as int? ?? 0).clamp(0, 2).toInt();
          _themeIndex = (data['themeIndex'] as int? ?? 0).clamp(0, 4).toInt();
          _visualSpeed = (data['visualSpeed'] as int? ?? 1).clamp(0, 2).toInt();
          _reverseVisual = data['reverseVisual'] as bool? ?? false;
          _reduceMotion = data['reduceMotion'] as bool? ?? false;
          _startTone = (data['startTone'] as int? ?? 0).clamp(0, 2).toInt();
          _endTone = (data['endTone'] as int? ?? 1).clamp(0, 2).toInt();
          _haptic = data['haptic'] as bool? ?? true;
          _highContrast = data['highContrast'] as bool? ?? false;
          highContrastSelection.value = _highContrast;
          paletteSelection.value = _themeIndex;
          _tick = data['tick'] as bool? ?? false;
          _focus = data['focus'] as bool? ?? false;
          _focusExitLevel = (data['focusExitLevel'] as int? ?? 0).clamp(0, 2).toInt();
          _ambientSound = data['ambientSound'] as bool? ?? false;
          _task.text = _activeTask;
          _firstStep.text = _activeFirstStep;
          _sessionResumeNote.text = _activeResumeNote;
          _breakMinutesController.text = '$_breakMinutes';
          if (nextTotal > 0) _minutes.text = '${nextTotal ~/ 60000}';
          _interval.text = '${data['interval'] ?? 0}';
        }
        _loaded = true;
      });
      if (nextState != 3 && _breakSnoozeDue != null) _clearBreakSnooze();
      _completionSync?.cancel();
      if (nextState == 3 && previousState != 3 && _breakMinutes > 0 && _activeTask != 'استراحة' && !_breakPromptShown) {
        _breakPromptShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) unawaited(_offerBreak()); });
      }
      if (nextState == 0) _breakPromptShown = false;
      if (nextState == 1 && nextLeft > 0) {
        _completionSync = Timer(
          Duration(milliseconds: nextLeft + 120),
          _syncFromEngine,
        );
      }
    } on PlatformException {
      if (mounted) setState(() => _loaded = true);
    } on MissingPluginException {
      if (mounted) setState(() => _loaded = true);
    } finally {
      _syncing = false;
      if (_syncAgain && mounted) {
        _syncAgain = false;
        unawaited(_syncFromEngine());
      }
    }
  }

  Future<bool> _invoke(String method, [Map<String, Object>? arguments]) async {
    try {
      await _bridge.invokeMethod<void>(method, arguments);
      await _syncFromEngine();
      return true;
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'تعذر تنفيذ العملية');
      return false;
    } on MissingPluginException {
      if (mounted) _showMessage('المؤقت متاح على Android فقط');
      return false;
    }
  }

  Future<bool> _saveSettings() => _invoke('settings', {
        'visual': _visual, 'sound': _sound, 'themeIndex': _themeIndex,
        'visualSpeed': _visualSpeed, 'reverseVisual': _reverseVisual, 'reduceMotion': _reduceMotion,
        'highContrast': _highContrast,
        'startTone': _startTone, 'endTone': _endTone, 'haptic': _haptic,
        'tick': _tick,
        'focus': _focus, 'focusExitLevel': _focusExitLevel, 'ambientSound': _ambientSound,
        'interval': (int.tryParse(_interval.text) ?? 0).clamp(0, 1440).toInt(),
        'breakMinutes': (int.tryParse(_breakMinutesController.text) ?? 0).clamp(0, 180).toInt(),
      });

  Future<bool> _beginSession() async {
    final task = _task.text.trim();
    final duration = int.tryParse(_minutes.text);
    if (task.isEmpty || duration == null || duration < 1 || duration > 1440) {
      _showMessage('أدخل المهمة ومدة بين 1 و1440 دقيقة');
      return false;
    }
    if (!await _saveSettings()) return false;
    _breakPromptShown = false;
    return _invoke('start', {'task': task, 'minutes': duration, 'firstStep': _firstStep.text.trim(), 'resumeNote': _sessionResumeNote.text.trim()});
  }

  void _clearBreakSnooze() {
    _breakSnoozeTimer?.cancel();
    _breakSnoozeTimer = null;
    _breakSnoozeDue = null;
  }

  void _scheduleBreakSnooze() {
    _breakSnoozeTimer?.cancel();
    _breakSnoozeDue = flowBreakSnoozeDueAt(DateTime.now());
    _breakSnoozeTimer = Timer(flowBreakSnoozeDelay, _maybeShowSnoozedBreak);
    _showMessage('أُجّل تذكير الاستراحة 5 دقائق داخل التطبيق؛ لن يظهر بعد إغلاقه، ولا يرسل إشعارًا نظاميًا.');
  }

  void _maybeShowSnoozedBreak() {
    final dueAt = _breakSnoozeDue;
    if (dueAt == null) return;
    final appResumed = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    final sessionCompleted = _state == 3 && _activeTask != 'استراحة';
    if (!flowBreakSnoozeIsDue(
      dueAt: dueAt,
      now: DateTime.now(),
      appResumed: appResumed,
      sessionCompleted: sessionCompleted,
    )) return;
    _breakSnoozeTimer = null;
    _breakSnoozeDue = null;
    _breakPromptShown = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _state == 3) unawaited(_offerBreak());
    });
  }

  Future<void> _offerBreak() async {
    if (!mounted || _breakMinutes <= 0) return;
    final now = DateTime.now();
    final suggestion = proposeFlowBreak(
      tasks: _flowTasks,
      focusedTaskTitle: _activeTask,
      minuteOfDay: now.hour * 60 + now.minute,
      preferredMinutes: _breakMinutes,
    );
    if (suggestion == null) return;
    final nextTask = suggestion.nextTask;
    final message = nextTask == null
        ? 'هل تريد استراحة اختيارية لمدة ${suggestion.minutes} دقيقة؟'
        : 'هل تريد استراحة اختيارية لمدة ${suggestion.minutes} دقيقة؟ المهمة التالية «${nextTask.title}» تبدأ الساعة ${formatFlowMinute(nextTask.startMinute)}؛ جُعلت المدة ضمن الفاصل المتاح.';
    final choice = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text('انتهت الجلسة'),
      content: Text(message),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(context, 'skip'), child: Text('تخطي الآن')),
        TextButton(onPressed: ()=>Navigator.pop(context, 'snooze'), child: Text('تأجيل 5 دقائق')),
        FilledButton(onPressed: ()=>Navigator.pop(context, 'start'), child: Text('ابدأ الاستراحة')),
      ],
    ));
    if (choice == 'snooze' && mounted) {
      _scheduleBreakSnooze();
      return;
    }
    if (choice == 'start' && mounted) {
      _clearBreakSnooze();
      await _invoke('start', {'task':'استراحة', 'minutes':suggestion.minutes, 'firstStep':'', 'resumeNote':''});
    }
  }

  Future<void> _requestScreenPinning() async {
    final requested = await _invoke('screenPinningStart');
    if (requested && mounted) {
      _showMessage('أُرسل طلب التثبيت إلى Android؛ إن ظهر تأكيد، وافق عليه. لفك التثبيت استخدم طريقة النظام.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _prepareFlowSession(FlowTask task) async {
    final minuteOfDay = _flowNow.hour * 60 + _flowNow.minute;
    _task.text = task.title;
    _minutes.text = '${remainingFlowMinutes(task, minuteOfDay).clamp(1, 1440).toInt()}';
    _firstStep.text = firstIncompleteFlowStep(task);
    _sessionResumeNote.text = task.resumeNote;
    await _openSetup();
  }

  Future<void> _openSetup() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) => _sheetFrame(
          context: sheetContext,
          title: 'تهيئة جلسة جديدة',
          subtitle: 'اختر مهمة واحدة ومدة مناسبة لها',
          children: [
            const SizedBox(height: 22),
            TextField(
              key: const ValueKey<String>('session-task-title'),
              controller: _task,
              textInputAction: TextInputAction.next,
              decoration: _inputDecoration('ما الذي تريد إنجازه؟', Icons.edit_note_rounded),
            ),
            const SizedBox(height: 10),
            TextField(key: const ValueKey<String>('session-first-step'), controller: _firstStep, textInputAction: TextInputAction.next,
              decoration: _inputDecoration('أول خطوة صغيرة', Icons.flag_outlined)),
            const SizedBox(height: 10),
            TextField(key: const ValueKey<String>('session-resume-note'), controller: _sessionResumeNote, maxLines: 2,
              decoration: _inputDecoration('ملاحظة للعودة بعد التوقف', Icons.bookmark_outline_rounded)),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey<String>('session-duration-minutes'),
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration('المدة بالدقائق', Icons.schedule_rounded),
            ),
            const SizedBox(height: 13),
            Wrap(
              spacing: 8,
              children: [25, 50, 90].map((value) => ActionChip(
                label: Text('$value دقيقة'),
                onPressed: () {
                  updateSheet(() => _minutes.text = '$value');
                },
              )).toList(),
            ),
            if (_suggestedMinutes > 0) Padding(padding: const EdgeInsets.only(top: 8),
              child: ActionChip(avatar: Icon(Icons.auto_awesome_outlined, size: 17),
                label: Text(focusSuggestionLabel(_suggestedMinutes, _suggestionSampleCount)),
                onPressed: ()=>updateSheet(()=>_minutes.text='$_suggestedMinutes'))),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final started = await _beginSession();
                  if (started && sheetContext.mounted) {
                    Navigator.of(sheetContext).pop();
                  }
                },
                icon: Icon(Icons.play_arrow_rounded),
                label: Text('ابدأ التركيز'),
                style: FilledButton.styleFrom(
                  backgroundColor: ink,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsSwitch({required String title, required String subtitle, required bool value, required ValueChanged<bool> onChanged, String? controlKey}) =>
Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: MergeSemantics(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(12) >= 18;
        final stackControl = largeText || constraints.maxWidth < 330;
        final labels = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, textAlign: TextAlign.right,
                style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
            Text(subtitle, textAlign: TextAlign.right,
                style: TextStyle(color: muted, fontSize: 12)),
          ],
        );
        final control = Switch(key: controlKey == null ? null : ValueKey<String>(controlKey), value: value, onChanged: onChanged);
        if (stackControl) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              labels,
              Align(alignment: AlignmentDirectional.centerEnd, child: control),
            ],
          );
        }
        return Row(children: [Expanded(child: labels), control]);
      },
    ),
  ),
);
Future<void> _openPreferences() async {
    final largeText = MediaQuery.textScalerOf(context).scale(12) >= 18;
    final optionColumns = MediaQuery.sizeOf(context).width < 400 || largeText ? 1 : 2;
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, updateSheet) => _sheetFrame(
        context: sheetContext, title: 'تجربة المؤقت',
        subtitle: 'اختر التصميم المناسب، ويمكنك إخفاء المؤثر متى شئت.',
        children: [
          const SizedBox(height: 12),
          Text('المظهر والحركة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 6),
          DropdownButtonFormField<int>(key: const ValueKey<String>('theme-palette-picker'), value: _themeIndex, isExpanded: true,
            decoration: _inputDecoration('لوحة الألوان', Icons.palette_outlined),
            items: const [DropdownMenuItem(value:0,child:Text('أخضر مشرق')),DropdownMenuItem(value:1,child:Text('أزرق هادئ')),DropdownMenuItem(value:2,child:Text('بنفسجي ناعم')),DropdownMenuItem(value:3,child:Text('فيروزي')),DropdownMenuItem(value:4,child:Text('ذهبي فاتح'))],
            onChanged:(value){if(value!=null){updateSheet(()=>_themeIndex=value);paletteSelection.value=value;unawaited(_saveSettings());}}),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(key: const ValueKey<String>('timer-motion-picker'), value: _visualSpeed, isExpanded:true,
            decoration:_inputDecoration('استجابة التقدم البصري',Icons.speed_rounded),
            items:const [DropdownMenuItem(value:0,child:Text('تدرج هادئ')),DropdownMenuItem(value:1,child:Text('منتظم')),DropdownMenuItem(value:2,child:Text('تقدم أسرع في البداية'))],
            onChanged:(value){if(value!=null){updateSheet(()=>_visualSpeed=value);unawaited(_saveSettings());}}),
          _settingsSwitch(title:'عكس اتجاه التقدم المرئي',subtitle:'لا يغيّر مدة المؤقت الفعلية',value:_reverseVisual,onChanged:(value){updateSheet(()=>_reverseVisual=value);unawaited(_saveSettings());}),
          _settingsSwitch(title:'تقليل حركة الرسم',subtitle:'يحدّث العرض على فواصل أهدأ',value:_reduceMotion,onChanged:(value){updateSheet(()=>_reduceMotion=value);unawaited(_saveSettings());}),
          _settingsSwitch(title:'تباين أعلى', subtitle:'نص أوضح وخلفية أفتح؛ يُحفظ على هذا الجهاز', value: _highContrast,
            controlKey: 'high-contrast-setting',
            onChanged: (value) { setState(() => _highContrast = value); updateSheet(() => _highContrast = value); highContrastSelection.value = value; unawaited(_saveSettings()); }),
          const SizedBox(height: 15),
          Text('اختر شكل المؤقت', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 9),
          GridView.builder(
            itemCount: shapeNames.length, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: optionColumns,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: largeText ? 156 : (optionColumns == 1 ? 100 : 88),
            ),
            itemBuilder: (context, index) {
              final visualIndex = index < 10 ? index : index + 1;
              final selected = _visual == visualIndex;
              return Semantics(
                key: ValueKey<String>('timer-option-$index'), container: true, button: true,
                selected: selected, label: shapeNames[index], excludeSemantics: true,
                child: InkWell(borderRadius: BorderRadius.circular(15), onTap: () {
                  updateSheet(() => _visual = visualIndex); unawaited(_saveSettings());
                }, child: Container(padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: selected ? selectedSurfaceColor : softSurfaceColor,
                    borderRadius: BorderRadius.circular(15), border: Border.all(color: selected ? selectedOutlineColor : outlineColor, width: selected ? 1.5 : 1)),
                  child: Stack(fit: StackFit.expand, children: [
Align(alignment: AlignmentDirectional.topStart, child: SizedBox(width: 42, height: 42,
child: ClipRRect(borderRadius: BorderRadius.circular(9), child: CustomPaint(painter: TimerShapePainter(progress: .64, style: visualIndex, paletteIndex: paletteSelection.value, highContrast: highContrastSelection.value))))),
if (selected) Align(alignment: AlignmentDirectional.topEnd, child: Icon(Icons.check_circle_rounded, size: 20, color: selectedOutlineColor)),
PositionedDirectional(start: 0, end: 0, bottom: 0, child: Text(shapeNames[index], maxLines: largeText ? 3 : 2,
softWrap: true, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right,
style: TextStyle(fontSize: 12, height: 1.15, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: ink))),
]))));
            },
          ),
          _settingsSwitch(title: 'إخفاء المؤثر المرئي', subtitle: 'يبقى عدّاد الوقت ظاهرًا', value: _visual == 10, onChanged: (value) { updateSheet(() => _visual = value ? 10 : 0); unawaited(_saveSettings()); }),
          const Divider(height: 1),
          _settingsSwitch(title: 'تكتكة كل ثانية', subtitle: 'اختيارية ويمكن إيقافها', value: _tick, onChanged: (value) { updateSheet(() => _tick = value); unawaited(_saveSettings()); }),
          const Divider(height: 1),
          _settingsSwitch(title: 'صوت المطر المحيطي', subtitle: 'تسجيل محلي؛ متوقف افتراضيًا ويعمل أثناء الجلسة فقط', value: _ambientSound, controlKey: 'ambient-sound-setting', onChanged: (value) { updateSheet(() => _ambientSound = value); unawaited(_saveSettings()); }),
          const Divider(height: 1),
          _settingsSwitch(title: 'وضع التركيز', subtitle: 'تأكيد عند الرجوع، والخروج متاح دائمًا', value: _focus, onChanged: (value) { updateSheet(() => _focus = value); unawaited(_saveSettings()); }),
          if (_focus) DropdownButtonFormField<int>(
            key: const ValueKey<String>('focus-exit-level-picker'),
            value: _focusExitLevel,
            isExpanded: true,
            decoration: _inputDecoration('مستوى تأكيد الخروج', Icons.shield_outlined),
            items: const [
              DropdownMenuItem(value: 0, child: Text('خفيف: تأكيد واحد')),
              DropdownMenuItem(value: 1, child: Text('متوازن: تأكيد إضافي للخروج')),
              DropdownMenuItem(value: 2, child: Text('قوي: تأكيد إضافي قبل الإيقاف أو الخروج')),
            ],
            onChanged: (value) { if (value != null) { updateSheet(() => _focusExitLevel = value); unawaited(_saveSettings()); } },
          ),
          if (_focus) Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, end: 4, bottom: 8),
            child: Text('يبقى خيار الخروج الطارئ متاحًا دائمًا، ولا يمنع التطبيق أزرار النظام.', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, height: 1.5, color: muted)),
          ),
           const SizedBox(height: 6),
           OutlinedButton.icon(
             key: const ValueKey<String>('screen-pinning-action'),
             onPressed: _requestScreenPinning,
             icon: const Icon(Icons.push_pin_outlined),
             label: const Text('طلب تثبيت الشاشة'),
           ),
           Padding(
             padding: const EdgeInsetsDirectional.only(start: 4, end: 4, bottom: 8),
             child: Text(
               'يرسل طلبًا إلى Android؛ لا يمنع المكالمات ولا يفعّل قفل الأجهزة المُدارة. فكّه من تعليمات النظام.',
               textAlign: TextAlign.right,
               style: TextStyle(fontSize: 12, height: 1.5, color: muted),
             ),
           ),
          const SizedBox(height: 12),
          TextField(controller: _interval, keyboardType: TextInputType.number,
            decoration: _inputDecoration('التذكير بالدقائق', Icons.notifications_active_outlined).copyWith(helperText: 'صفر لإيقافه'), onSubmitted: (_) => _saveSettings()),
          const SizedBox(height: 8),
          TextField(controller:_breakMinutesController,keyboardType:TextInputType.number,
            decoration:_inputDecoration('اقتراح استراحة بعد الجلسة بالدقائق',Icons.coffee_outlined).copyWith(helperText:'صفر لإيقاف الاقتراح'),onSubmitted:(_)=>_saveSettings()),
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(key:const ValueKey<String>('sound-picker'),value:_sound,isExpanded:true,decoration:_inputDecoration('نغمة التذكير',Icons.graphic_eq_rounded),
            items:const [DropdownMenuItem(value:0,child:Text('صفير قصير')),DropdownMenuItem(value:1,child:Text('جرس')),DropdownMenuItem(value:2,child:Text('نغمة رقمية'))],
            onChanged:(value){if(value!=null){updateSheet(()=>_sound=value);unawaited(_saveSettings());}}),
          const SizedBox(height:8),
          DropdownButtonFormField<int>(key:const ValueKey<String>('start-tone-picker'),value:_startTone,isExpanded:true,decoration:_inputDecoration('تنبيه بداية الجلسة',Icons.play_circle_outline_rounded),
            items:const [DropdownMenuItem(value:0,child:Text('صفير')),DropdownMenuItem(value:1,child:Text('جرس')),DropdownMenuItem(value:2,child:Text('نغمة رقمية'))],
            onChanged:(value){if(value!=null){updateSheet(()=>_startTone=value);unawaited(_saveSettings());}}),
          const SizedBox(height:8),
          DropdownButtonFormField<int>(key:const ValueKey<String>('end-tone-picker'),value:_endTone,isExpanded:true,decoration:_inputDecoration('تنبيه نهاية الجلسة',Icons.stop_circle_outlined),
            items:const [DropdownMenuItem(value:0,child:Text('صفير')),DropdownMenuItem(value:1,child:Text('جرس')),DropdownMenuItem(value:2,child:Text('نغمة رقمية'))],
            onChanged:(value){if(value!=null){updateSheet(()=>_endTone=value);unawaited(_saveSettings());}}),
          _settingsSwitch(title:'اهتزاز عند البداية والنهاية',subtitle:'يمكن إيقافه من هنا',value:_haptic,onChanged:(value){updateSheet(()=>_haptic=value);unawaited(_saveSettings());}),
          const SizedBox(height:14),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: () async { await _saveSettings(); if (sheetContext.mounted) Navigator.of(sheetContext).pop(); },
            icon: Icon(Icons.check_rounded), label: Text('حفظ الإعدادات'))),
          const SizedBox(height: 8),
          Text('قد تؤثر إعدادات البطارية والإشعارات في استمرار الصوت بالخلفية. وضع التركيز لا يمنع المكالمات أو أزرار النظام.', style: TextStyle(color: muted, fontSize: 12, height: 1.6)),
        ],
      )),
    );
  }

  Widget _sheetFrame({
    required BuildContext context,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(top: false, child: Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      padding: EdgeInsets.fromLTRB(22, 10, 22, 22 + bottom),
      decoration: BoxDecoration(color: surfaceColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: Container(width: 42, height: 4,
            decoration: BoxDecoration(color: outlineColor.withAlpha(90), borderRadius: BorderRadius.circular(8)))),
          const SizedBox(height: 21),
          Text(title, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 5),
          Text(subtitle, style: TextStyle(color: muted, fontSize: 14)),
          ...children,
        ],
      )),
    ));
  }

  InputDecoration _inputDecoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: muted),
        filled: true,
        fillColor: subtleSurfaceColor,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: outlineColor.withAlpha(110))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: mint, width: 1.5)),
      );

  Widget _flowPanel() {
    final s = resolveFlow(_flowTasks, _flowNow.hour * 60 + _flowNow.minute);
    final motionOff = shouldReduceMotion(
      userPreference: _reduceMotion,
      systemPreference: MediaQuery.of(context).disableAnimations,
    );
    final stackedSlots = MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(12) >= 18;
    Widget flowTitle(String label, String? title) => Text(title ?? '—',
      key: ValueKey<String>('flow-title-$label-${title ?? ''}'), maxLines: 2,
      overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
      style: TextStyle(fontSize: label == 'الحالية' ? 12 : 11, color: ink,
        fontWeight: FontWeight.w700, height: 1.25));
    Widget slot(String label, FlowTask? task, {bool active = false}) => AnimatedContainer(
      duration: motionOff ? Duration.zero : const Duration(milliseconds: 240), curve: Curves.easeOutCubic,
      constraints: BoxConstraints(minHeight: active ? 112 : 84),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
      decoration: BoxDecoration(
        color: active ? selectedSurfaceColor : surfaceColor,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: active ? selectedOutlineColor : outlineColor,
          width: active ? 1.5 : 1,
        ),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, color: active ? selectedOutlineColor : muted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        if (active)
          AnimatedSwitcher(
            key: const ValueKey<String>('flow-current-title-transition'),
            duration: motionOff ? Duration.zero : const Duration(milliseconds: 180),
            transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
            child: flowTitle(label, task?.title),
          )
        else flowTitle(label, task?.title),
        if (task != null) ...[
          const SizedBox(height: 4),
          Text('${formatFlowMinute(task.startMinute)}–${formatFlowMinute(task.endMinute)}',
            style: TextStyle(fontSize: 9, color: active ? const Color(0xFF65745F) : muted)),
          if (task.subtasks.isNotEmpty) ...[
            Text('${task.completedSubtaskCount}/${task.subtasks.length} خطوات مكتملة',style:TextStyle(fontSize:9,color:muted)),
            if (active) Padding(padding: const EdgeInsets.only(top: 5), child: LinearProgressIndicator(
              value: task.completedSubtaskCount / task.subtasks.length, minHeight: 4,
              color: mint, backgroundColor: outlineColor.withAlpha(45))),
          ],
          if (active) Text('متبقي ${remainingFlowMinutes(task, _flowNow.hour * 60 + _flowNow.minute)} دقيقة',
            key: const ValueKey<String>('flow-current-time-remaining'),
            style: TextStyle(fontSize:10,color:muted,fontWeight:FontWeight.w700)),
          if (active && task.resumeNote.isNotEmpty) Text(task.resumeNote,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:9,color:muted)),
        ],
      ]),
    );
    final previous = slot('السابقة', s.previous);
    final current = slot('الحالية', s.current, active: true);
    final next = slot('التالية', s.next);
    final slots = stackedSlots
        ? Column(children: [previous, const SizedBox(height: 6), current, const SizedBox(height: 6), next])
        : Row(children: [Expanded(child: previous), const SizedBox(width: 5),
            Expanded(flex: 2, child: current), const SizedBox(width: 5), Expanded(child: next)]);
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 13, 13, 14),
      decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(23), border: Border.all(color: outlineColor.withAlpha(45))),
      child: Column(children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8, runSpacing: 0, children: [
            Text('فلو | خطة اليوم', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
            TextButton.icon(onPressed: _openFlowEditor, icon: Icon(Icons.edit_calendar_rounded, size: 17),
              label: Text('إدارة')),
          ]),
        slots,
        if (s.current != null) ...[
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            key: const ValueKey<String>('flow-current-session-setup'),
            onPressed: () => _prepareFlowSession(s.current!),
            icon: const Icon(Icons.playlist_add_check_circle_rounded),
            label: const Text('جهّز جلسة المهمة'),
            style: FilledButton.styleFrom(backgroundColor: mint, foregroundColor: ink,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
          )),
          const SizedBox(height: 4),
          Text('تُملأ بيانات الجلسة فقط؛ ابدأها بعد مراجعتها', textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 10)),
        ],
        const SizedBox(height: 7),
        Text(_flowTasks.isEmpty ? 'أضف مهام اليوم لتنتقل بينها تلقائيًا حسب الوقت' : 'تتغير المهمة الحالية تلقائيًا مع وقت الجهاز',
          textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11)),
      ]),
    );
  }

  String get _statusLabel => switch (_state) {
        1 => 'جلسة جارية',
        2 => 'متوقفة مؤقتًا',
        3 => 'اكتملت الجلسة',
        _ => 'مساحتك للتركيز',
      };

  Future<bool> _handleBack() async {
    if (!_focus || _state != 1) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('مغادرة جلسة التركيز؟'),
        content: Text('اختر المتابعة أو الإيقاف والخروج. يبقى الخروج الطارئ متاحًا، ولا يمنع التطبيق أزرار النظام.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'stay'), child: Text('متابعة')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'pause'), child: Text('إيقاف مؤقت والخروج')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'exit'), child: Text('خروج')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'emergency'), child: Text('خروج طارئ الآن')),
        ],
      ),
    );
    if (choice == null || choice == 'stay') return false;
    if (choice == 'emergency') return true;
    if (requiresSecondExitConfirmation(level: _focusExitLevel, action: choice)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('تأكيد مغادرة الجلسة'),
          content: Text(choice == 'pause' ? 'سيُوقف المؤقت قبل الخروج.' : 'سيبقى المؤقت جاريًا بعد مغادرة الشاشة.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text('العودة للجلسة')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text('تأكيد الخروج')),
          ],
        ),
      );
      if (confirmed != true) return false;
    }
    if (choice == 'pause') await _invoke('pause');
    return true;
  }

  Future<void> _confirmAndLeave() async {
    final leave = await _handleBack();
    if (leave && mounted) {
      setState(() => _focus = false);
      await _saveSettings();
      if (mounted) Navigator.of(context).pop();
    }
  }

  Widget _header() => Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: ink,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.hourglass_bottom_rounded, color: mint, size: 25),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Masar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink, letterSpacing: .2)),
                SizedBox(height: 2),
                Text('مسار هادئ نحو إنجازك', style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'الإعدادات',
            onPressed: _openPreferences,
            icon: Icon(Icons.tune_rounded),
            style: IconButton.styleFrom(backgroundColor: subtleSurfaceColor, foregroundColor: ink),
          ),
        ],
      );

  Widget _statusPill() => Container(
    key: const ValueKey<String>('timer-status-pill'),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: selectedSurfaceColor, borderRadius: BorderRadius.circular(30), border: Border.all(color: outlineColor.withAlpha(45))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(color: mint, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Flexible(child: Text(_statusLabel, maxLines: 2, softWrap: true, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w700))),
    ]),
  );

  Widget _timerPanel(double screenHeight) {
    final compactHeader = MediaQuery.sizeOf(context).width < 390 ||
        MediaQuery.textScalerOf(context).scale(12) >= 18;
    final h = (screenHeight * .37).clamp(245.0, 330.0).toDouble();
    return Container(decoration: BoxDecoration(color: surfaceColor, borderRadius: BorderRadius.circular(26),
      border: Border.all(color: outlineColor.withAlpha(55)), boxShadow: [BoxShadow(color: ink.withAlpha(16), blurRadius: 20, offset: const Offset(0, 7))]),
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 11, 10, 0), child: compactHeader
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('مساحة تركيزك', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800))),
                IconButton(tooltip: _fullScreen ? 'عودة' : 'عرض كامل', onPressed: () => setState(() => _fullScreen = !_fullScreen),
                  icon: Icon(_fullScreen ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded, color: ink, size: 20), visualDensity: VisualDensity.compact),
              ]),
              Align(alignment: Alignment.centerLeft, child: _statusPill()),
            ])
          : Row(children: [
              Expanded(child: Text('مساحة تركيزك', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800))),
              _statusPill(),
              IconButton(tooltip: _fullScreen ? 'عودة' : 'عرض كامل', onPressed: () => setState(() => _fullScreen = !_fullScreen),
                icon: Icon(_fullScreen ? Icons.close_fullscreen_rounded : Icons.open_in_full_rounded, color: ink, size: 20), visualDensity: VisualDensity.compact),
            ])),
        SmoothTimerFace(leftMilliseconds: _liveLeft, totalMilliseconds: _total, running: _state == 1, visual: _visual, shapeHeight: _visual == 10 ? 0 : h, visualSpeed: _visualSpeed,
          reverseVisual: _reverseVisual, reduceMotion: shouldReduceMotion(userPreference: _reduceMotion, systemPreference: MediaQuery.of(context).disableAnimations)),
        Padding(padding: const EdgeInsets.fromLTRB(16, 1, 16, 14), child: Column(children: [
          Text(_activeTask.isEmpty ? 'ابدأ من الشيء الأهم' : _activeTask, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w800)),
          if (_activeFirstStep.isNotEmpty) Padding(padding:const EdgeInsets.only(top:3),child:Text('الخطوة الآن: $_activeFirstStep',maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:11))),
          if (_activeResumeNote.isNotEmpty && _state == 2) Padding(padding:const EdgeInsets.only(top:3),child:Text('للعودة: $_activeResumeNote',maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:11))),
          const SizedBox(height: 3), Text(_state == 1 ? 'ثانية بعد ثانية، بخطوات ثابتة' : 'دقيقة واحدة تكفي لتبدأ', style: TextStyle(color: muted, fontSize: 11)),
        ])),
      ]));
  }

  Widget _expandedTimer() => SafeArea(
    minimum: const EdgeInsets.fromLTRB(12, 8, 12, 28),
    child: _shapeOnly
      ? GestureDetector(
          key: const ValueKey<String>('shape-only-exit'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _shapeOnly = false),
          child: Semantics(button: true, label: 'اضغط لإظهار عناصر التحكم',
            child: SmoothTimerFace(leftMilliseconds: _liveLeft, totalMilliseconds: _total,
              running: _state == 1, visual: _visual, shapeHeight: 0, expanded: true,
              shapeOnly: true, visualSpeed: _visualSpeed, reverseVisual: _reverseVisual,
              reduceMotion: shouldReduceMotion(userPreference: _reduceMotion, systemPreference: MediaQuery.of(context).disableAnimations))))
      : Column(children: [
          Row(children: [
            Expanded(child: Text('مساحة تركيزك', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w800))),
            IconButton(tooltip: 'الشكل فقط', onPressed: () => setState(() => _shapeOnly = true),
              icon: Icon(Icons.visibility_off_outlined, color: ink)),
            IconButton(tooltip: 'عودة', onPressed: () => setState(() => _fullScreen = false),
              icon: Icon(Icons.close_fullscreen_rounded, color: ink)),
          ]),
          Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(20),
            child: SmoothTimerFace(leftMilliseconds: _liveLeft, totalMilliseconds: _total,
              running: _state == 1, visual: _visual, shapeHeight: 0, expanded: true,
              visualSpeed: _visualSpeed, reverseVisual: _reverseVisual, reduceMotion: shouldReduceMotion(userPreference: _reduceMotion, systemPreference: MediaQuery.of(context).disableAnimations)))),
          const SizedBox(height: 8),
          _controls(),
        ]),
  );


  Widget _controls() {
    if (_state == 0 || _state == 3) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _openSetup,
          icon: Icon(Icons.play_arrow_rounded),
          label: Text('اضبط جلسة'),
          style: FilledButton.styleFrom(
            backgroundColor: mint,
            foregroundColor: ink,
            padding: const EdgeInsets.symmetric(vertical: 15),
            textStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          ),
        ),
      );
    }
    final pause = FilledButton.icon(
      onPressed: () => _invoke(_state == 1 ? 'pause' : 'resume'),
      icon: Icon(_state == 1 ? Icons.pause_rounded : Icons.play_arrow_rounded),
      label: Text(_state == 1 ? 'إيقاف مؤقت' : 'استئناف'),
      style: FilledButton.styleFrom(
        backgroundColor: mint,
        foregroundColor: ink,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: TextStyle(fontWeight: FontWeight.w800),
      ),
    );
    final finish = OutlinedButton.icon(
      onPressed: () => _invoke('end'),
      icon: Icon(Icons.stop_rounded),
      label: Text('إنهاء'),
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        side: BorderSide(color: outlineColor.withAlpha(150)),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
    final largeText = MediaQuery.textScalerOf(context).scale(12) >= 18;
    final narrow = MediaQuery.sizeOf(context).width < 340;
    if (largeText || narrow) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children:[
        pause, const SizedBox(height:8), finish,
      ]);
    }
    final interrupt = OutlinedButton.icon(
      onPressed: () => _invoke(_interruptionActive ? 'interruptionEnd' : 'interruptionStart'),
      icon: Icon(_interruptionActive ? Icons.replay_rounded : Icons.free_breakfast_outlined),
      label: Text(_interruptionActive ? 'العودة للتركيز' : 'سجّل مقاطعة'),
    );
    if (_interruptionActive) return Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      interrupt,const SizedBox(height:8),finish,
      Align(alignment:AlignmentDirectional.centerStart,child:Text('مقاطعات مسجلة: $_interruptionCount',style:TextStyle(color:muted,fontSize:11))),
    ]);
    return Column(mainAxisSize:MainAxisSize.min,children:[
      Row(children:[Expanded(child:pause), const SizedBox(width:10), Expanded(child:finish)]),
      const SizedBox(height:6),interrupt,
    ]);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([paletteSelection, highContrastSelection]),
    builder: (context, _) => _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) => PopScope(
    canPop: !_fullScreen && (!_focus || _state != 1),
    onPopInvokedWithResult: (didPop, result) { if (!didPop) { if (_shapeOnly) { setState(() => _shapeOnly = false); } else if (_fullScreen) { setState(() => _fullScreen = false); } else { unawaited(_confirmAndLeave()); } } },
    child: Scaffold(
      extendBody: _fullScreen,
      body: AnimatedSwitcher(
        key: const ValueKey<String>('screen-transition'),
        duration: accessibleMotionDuration(const Duration(milliseconds: 220),
          userPreference: _reduceMotion, systemPreference: MediaQuery.of(context).disableAnimations),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
        child: KeyedSubtree(
          key: ValueKey<String>(_fullScreen ? 'full-screen' : 'home'),
          child: _fullScreen ? _expandedTimer() : SafeArea(bottom: false, child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 8), child: _header()),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 18), children: [
          Text('خُذ وقتك، وابدأ بهدوء', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 4), Text('مساحة بسيطة لعملٍ واحد في كل مرة', style: TextStyle(fontSize: 13, color: muted)),
          const SizedBox(height: 13), _timerPanel(MediaQuery.sizeOf(context).height),
          const SizedBox(height: 14), _flowPanel(),
        ])),
      ])),),
      ),
      bottomNavigationBar: _fullScreen ? null : SafeArea(top: false, minimum: const EdgeInsets.only(bottom: 4),
        child: Container(padding: const EdgeInsets.fromLTRB(18, 8, 18, 10), color: canvasColor, child: _controls())),
    ),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _completionSync?.cancel();
    _flowTimer?.cancel();
    _clearBreakSnooze();
    _task.dispose();
    _minutes.dispose();
    _interval.dispose();
    _flowTitle.dispose();
    _flowSubtasks.dispose(); _flowResumeNote.dispose(); _firstStep.dispose(); _sessionResumeNote.dispose(); _breakMinutesController.dispose();
    super.dispose();
  }
}

class SmoothTimerFace extends StatefulWidget {
  const SmoothTimerFace({super.key, required this.leftMilliseconds, required this.totalMilliseconds, required this.running, required this.visual, required this.shapeHeight, this.expanded = false, this.shapeOnly = false, this.visualSpeed = 1, this.reverseVisual = false, this.reduceMotion = false});
  final int leftMilliseconds, totalMilliseconds; final bool running; final int visual; final double shapeHeight; final bool expanded;
  final int visualSpeed; final bool reverseVisual, reduceMotion, shapeOnly;
  @override State<SmoothTimerFace> createState() => _SmoothTimerFaceState();
}
class _SmoothTimerFaceState extends State<SmoothTimerFace> with SingleTickerProviderStateMixin {
  late final AnimationController _frame;
  final Stopwatch _elapsed = Stopwatch();
  late int _anchor;
  Timer? _reducedTicker;
  Timer? _clockTimer;
  late final ValueNotifier<String> _clockText;

  void _publishClock() {
    final next = clock(_remaining);
    if (_clockText.value != next) _clockText.value = next;
  }

  void _startTicker() {
    _elapsed..stop()..reset()..start();
    _reducedTicker?.cancel();
    _reducedTicker = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    if (widget.reduceMotion) {
      _frame.stop();
      _reducedTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _publishClock();
        setState(() {});
      });
    } else {
      _frame.repeat();
      _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _publishClock());
    }
    _publishClock();
  }

  void _stopTicker() {
    _reducedTicker?.cancel();
    _reducedTicker = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    _elapsed.stop();
    _frame..stop()..value = 0;
    _publishClock();
  }

  @override
  void initState() {
    super.initState();
    _anchor = math.max(0, widget.leftMilliseconds).toInt();
    _clockText = ValueNotifier<String>(clock(_anchor));
    _frame = AnimationController(vsync: this, duration: const Duration(seconds: 1));
    if (widget.running) _startTicker();
  }

  @override
  void didUpdateWidget(covariant SmoothTimerFace old) {
    super.didUpdateWidget(old);
    if (widget.leftMilliseconds != old.leftMilliseconds ||
        widget.running != old.running || widget.reduceMotion != old.reduceMotion) {
      _anchor = math.max(0, widget.leftMilliseconds).toInt();
      if (widget.running) {
        _startTicker();
      } else {
        _stopTicker();
      }
    } else {
      _publishClock();
    }
  }

  int get _remaining => widget.running
      ? remainingAt(_anchor, _elapsed.elapsedMilliseconds)
      : math.max(0, _anchor).toInt();

  Widget _clockSwitcher(double size) => ValueListenableBuilder<String>(
        valueListenable: _clockText,
        builder: (context, time, _) => AnimatedSwitcher(
          key: ValueKey<String>(widget.expanded ? 'timer-clock-expanded' : 'timer-clock-inline'),
          duration: widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 190),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, .10), end: Offset.zero).animate(animation),
              child: child,
            ),
          ),
          child: Text(
            time,
            key: ValueKey<String>(time),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: ink,
              fontSize: size,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 1.2,
              height: 1.1,
            ),
          ),
        ),
      );

  Widget _art() {
    CustomPaint paint(double left, Widget? child) {
      final rawProgress = progressOf(widget.totalMilliseconds, left.round());
      final isOrbit = widget.visual >= 11 && widget.visual <= 13;
      final visualProgress = visualProgressOf(
        rawProgress,
        widget.visualSpeed,
        isOrbit ? false : widget.reverseVisual,
      );
      return CustomPaint(
          key: ValueKey<String>(widget.expanded ? 'timer-art-expanded' : 'timer-art-inline'),
          painter: TimerShapePainter(
            progress: visualProgress,
            reverseOrbitDirection: isOrbit && widget.reverseVisual,
            style: widget.visual,
            paletteIndex: paletteSelection.value,
            highContrast: highContrastSelection.value,
          ),
          child: child,
        );
    }

    if (widget.reduceMotion) return paint(_remaining.toDouble(), const SizedBox.expand());
    return AnimatedBuilder(
      animation: _frame,
      builder: (context, child) => paint(_remaining.toDouble(), child),
      child: const SizedBox.expand(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).width < 360 ? 34.0 : 42.0;
    final art = _art();
    if (widget.expanded) {
      if (widget.shapeOnly) return art;
      return Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
            decoration: BoxDecoration(
              color: surfaceColor.withAlpha(242),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: outlineColor.withAlpha(55)),
              boxShadow: const [BoxShadow(color: Color(0x1714202B), blurRadius: 14, offset: Offset(0, 4))],
            ),
            child: _clockSwitcher(size),
          ),
        ),
        Expanded(child: art),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(height: 4),
      Text('الوقت المتبقي', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
      const SizedBox(height: 1),
      _clockSwitcher(size),
      const SizedBox(height: 5),
      SizedBox(height: widget.visual == 10 ? 0 : widget.shapeHeight, width: double.infinity, child: art),
    ]);
  }

  @override
  void dispose() {
    _reducedTicker?.cancel();
    _clockTimer?.cancel();
    _elapsed.stop();
    _clockText.dispose();
    _frame.dispose();
    super.dispose();
  }
}
class TimerShapePainter extends CustomPainter {
  const TimerShapePainter({required this.progress, required this.style, this.paletteIndex = 0, this.highContrast = false, this.reverseOrbitDirection = false});
  final double progress; final int style, paletteIndex; final bool highContrast, reverseOrbitDirection;
  @override void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final palette = masarPalettes[paletteIndex.clamp(0, masarPalettes.length - 1).toInt()];
    final green = highContrast ? const Color(0xFF155724) : palette.accent;
    final lime = highContrast ? const Color(0xFF2E7D32) : palette.highlight;
    final gold = highContrast ? const Color(0xFF8A5A00) : palette.gold;
    final sky = highContrast ? const Color(0xFF0E4A65) : palette.sky;
    final neutral = highContrast ? const Color(0xFFF2F2F2) : Color.lerp(palette.panel, palette.canvas, .58)!;
    final topSurface = highContrast ? Colors.white : Color.lerp(palette.panel, palette.canvas, .16)!;
    final edgeColor = highContrast ? Colors.black54 : Color.lerp(palette.ink, palette.canvas, .52)!;
    final p = progress.clamp(0.0, 1.0).toDouble(), w = size.width, h = size.height, c = Offset(w/2,h/2), full = Offset.zero & size;
    final bg = Paint()..shader = LinearGradient(begin: Alignment.topCenter,end: Alignment.bottomCenter,colors:[topSurface,neutral]).createShader(full);
    final edge = Paint()..color=edgeColor.withAlpha(145)..style=PaintingStyle.stroke..strokeWidth=1.5..isAntiAlias=true;
    canvas.drawRect(full,bg);
    canvas.save();
    canvas.clipRect(full);
    switch(style) {
      case 0: final r=circleExpansionRadius(size,p), rect=Rect.fromCircle(center:c,radius:r); final paint=Paint()..shader=RadialGradient(colors:[lime,green]).createShader(rect); canvas.drawCircle(c,r,paint); break;
      case 1:
        final body=RRect.fromRectAndRadius(Rect.fromLTWH(w*.31,h*.08,w*.38,h*.82),Radius.circular(w*.08)); canvas.drawRRect(body,Paint()..color=green.withAlpha(42));
        final rem=1-p; if(rem>.005){final top=body.bottom-body.height*rem, wax=Rect.fromLTRB(body.left+2,top,body.right-2,body.bottom-2); canvas.save();canvas.clipRRect(body);canvas.drawRect(wax,Paint()..shader=LinearGradient(colors:[gold,lime,green],begin:Alignment.topCenter,end:Alignment.bottomCenter).createShader(wax));canvas.restore();
          final fy=math.max(h*.04,top-h*.06);final flame=Path()..moveTo(c.dx,fy-h*.09)..quadraticBezierTo(c.dx+w*.055,fy-h*.01,c.dx,fy+h*.05)..quadraticBezierTo(c.dx-w*.055,fy-h*.01,c.dx,fy-h*.09)..close();canvas.drawPath(flame,Paint()..color=gold);}
        canvas.drawRRect(body,edge);break;
      case 2: final height=h*p;if(height>0){final rect=Rect.fromLTWH(0,h-height,w,height);canvas.drawRect(rect,Paint()..shader=LinearGradient(colors:[lime,green],begin:Alignment.topCenter,end:Alignment.bottomCenter).createShader(full));}break;
      case 3:
        final frame=Path()..moveTo(w*.16,h*.08)..lineTo(w*.84,h*.08)..cubicTo(w*.83,h*.30,w*.61,h*.39,c.dx,h*.5)..cubicTo(w*.39,h*.61,w*.17,h*.70,w*.16,h*.92)..lineTo(w*.84,h*.92)..cubicTo(w*.83,h*.70,w*.61,h*.61,c.dx,h*.5)..cubicTo(w*.39,h*.39,w*.17,h*.30,w*.16,h*.08)..close();canvas.drawPath(frame,Paint()..color=const Color(0x227A955E));canvas.save();canvas.clipPath(frame);
        final top=h*.42*(1-p);if(top>0){final y=h*.08+top,path=Path()..moveTo(w*.16,h*.08)..lineTo(w*.84,h*.08)..lineTo(c.dx+w*.34*(1-p),y)..lineTo(c.dx-w*.34*(1-p),y)..close();canvas.drawPath(path,Paint()..color=gold);}
        final bottom=h*.4*p;if(bottom>0){final y=h*.92-bottom,path=Path()..moveTo(w*.16,h*.92)..lineTo(w*.84,h*.92)..lineTo(c.dx+w*.34*p,y)..lineTo(c.dx-w*.34*p,y)..close();canvas.drawPath(path,Paint()..color=green);}canvas.restore();canvas.drawPath(frame,edge);break;
      case 4:
        final horizon=h*.7;canvas.drawRect(Rect.fromLTWH(0,horizon,w,h-horizon),Paint()..color=neutral);canvas.drawLine(Offset(0,horizon),Offset(w,horizon),edge);final r=math.min(w*.27,h*.56)*(.12+.88*p);canvas.drawCircle(Offset(c.dx,horizon),r,Paint()..color=gold);canvas.drawRect(Rect.fromLTWH(0,horizon,w,h-horizon),Paint()..color=neutral);break;
      case 5:
        const cols=10,rows=7;final gap=math.max(2.0,math.min(w,h)*.012),cw=(w-gap*(cols-1))/cols,ch=(h-gap*(rows-1))/rows,count=(p*cols*rows).round();
        for(var i=0;i<cols*rows;i++){final rect=Rect.fromLTWH((i%cols)*(cw+gap),(i~/cols)*(ch+gap),cw,ch);canvas.drawRRect(RRect.fromRectAndRadius(rect,Radius.circular(gap+1)),Paint()..color=i<count?(i~/cols).isEven?green:lime:green.withAlpha(28));}break;
      case 6:
        canvas.drawLine(Offset(w*.08,h*.9),Offset(w*.92,h*.9),edge);final top=h*(.88-.72*p),stem=Path()..moveTo(c.dx,h*.9)..cubicTo(c.dx-w*.05,h*.62,c.dx+w*.05,h*.36,c.dx,top);canvas.drawPath(stem,Paint()..color=green..style=PaintingStyle.stroke..strokeWidth=math.max(3.0,w*.012)..strokeCap=StrokeCap.round);
        for(var i=0;i<6;i++){if(p<(i+1)/7)continue;final y=h*(.78-i*.105),side=i.isEven?-1.0:1.0;canvas.save();canvas.translate(c.dx+side*w*.12,y);canvas.rotate(side*-.4);canvas.drawOval(Rect.fromCenter(center:Offset.zero,width:w*.25,height:h*.105),Paint()..color=i.isEven?green:lime);canvas.restore();}if(p>.04)canvas.drawCircle(Offset(c.dx,top),math.min(w,h)*.035,Paint()..color=gold);break;
      case 7: // Aurora curtains rise as the session advances.
        canvas.drawRect(full, Paint()..shader = LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [sky, neutral, topSurface],
        ).createShader(full));
        final auroraColors = [green, lime, sky, gold];
        for (var i = 0; i < auroraColors.length; i++) {
          final lane = i.toDouble();
          final x = w * (.08 + lane * .23);
          final curtain = Path()
            ..moveTo(x, h)
            ..cubicTo(x - w * .10, h * .72, x + w * .17, h * .45, x + w * .08, h * .08)
            ..cubicTo(x + w * .28, h * .37, x + w * .02, h * .70, x + w * .20, h);
          canvas.drawPath(curtain, Paint()..color = neutral.withAlpha(110)
            ..style = PaintingStyle.stroke..strokeWidth = math.max(5.0, w * .075)
            ..strokeCap = StrokeCap.round);
          canvas.save();
          canvas.clipRect(Rect.fromLTRB(0, h * (1 - p), w, h));
          canvas.drawPath(curtain, Paint()..color = auroraColors[i].withAlpha(190)
            ..style = PaintingStyle.stroke..strokeWidth = math.max(5.0, w * .075)
            ..strokeCap = StrokeCap.round);
          canvas.restore();
        }
        break;
      case 8: // A small bud opens into a bright eight-petal flower.
        canvas.drawRect(full, Paint()..color = neutral);
        final flowerCenter = Offset(c.dx, h * .47);
        final stem = Path()..moveTo(flowerCenter.dx, flowerCenter.dy + h * .04)
          ..cubicTo(c.dx - w * .03, h * .69, c.dx + w * .04, h * .83, c.dx, h * .97);
        canvas.drawPath(stem, Paint()..color = green..style = PaintingStyle.stroke
          ..strokeWidth = math.max(3.0, w * .018)..strokeCap = StrokeCap.round);
        for (var i = 0; i < 2; i++) {
          canvas.save();
          canvas.translate(c.dx, h * (.72 + i * .10));
          canvas.rotate(i == 0 ? -.55 : math.pi + .55);
          canvas.drawOval(Rect.fromCenter(center: Offset(0, -h * .035),
            width: w * .20, height: h * .085), Paint()..color = i == 0 ? lime : green);
          canvas.restore();
        }
        final bloom = .10 + .90 * p;
        for (var i = 0; i < 8; i++) {
          canvas.save();
          canvas.translate(flowerCenter.dx, flowerCenter.dy);
          canvas.rotate(i * math.pi / 4);
          final petalWidth = w * .105 * bloom;
          final petalLength = h * .19 * bloom;
          final petal = Rect.fromLTWH(-petalWidth / 2, -petalLength * .92,
              petalWidth, petalLength);
          canvas.drawRRect(RRect.fromRectAndRadius(petal, Radius.circular(petalWidth / 2)),
            Paint()..color = i.isEven ? gold : lime);
          canvas.restore();
        }
        canvas.drawCircle(flowerCenter, math.max(3.0, math.min(w, h) * .045), Paint()..color = gold);
        break;
      case 9:
        canvas.drawRect(full,Paint()..color=topSurface);const cols=4,rows=2;final gap=math.max(4.0,math.min(w,h)*.025),px=w*.09,py=h*.1,cw=(w-2*px-gap*(cols-1))/cols,ch=(h-2*py-gap)/rows,count=(p*cols*rows).round();
        for(var i=0;i<cols*rows;i++){final rect=Rect.fromLTWH(px+(i%cols)*(cw+gap),py+(i~/cols)*(ch+gap),cw,ch);canvas.drawRRect(RRect.fromRectAndRadius(rect,const Radius.circular(5)),Paint()..color=i<count?gold:edgeColor.withAlpha(65));}canvas.drawRRect(RRect.fromRectAndRadius(full,const Radius.circular(16)),edge);break;
      case 10: canvas.drawRect(full,Paint()..color=neutral);break;
      case 11:
      case 12:
      case 13:
        final route = timerOrbitPath(style, size);
        final metrics = route.computeMetrics().toList();
        if (metrics.isNotEmpty) {
          final metric = metrics.first;
          final rail = Paint()..color = edgeColor.withAlpha(75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(3.0, math.min(w, h) * .018)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas.drawPath(route, rail);
          if (p > 0) {
            final completed = completedOrbitPath(route, p, reverse: reverseOrbitDirection);
            canvas.drawPath(completed, Paint()..color = green
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(3.5, math.min(w, h) * .024)
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
          }
          final markerOffset = reverseOrbitDirection
              ? math.max(0.0, metric.length * (1 - p) - .001)
              : (p >= 1 ? math.max(0.0, metric.length - .001) : metric.length * p);
          final tangent = metric.getTangentForOffset(markerOffset);
          if (tangent != null) {
            final radius = math.max(4.0, math.min(w, h) * .035);
            canvas.drawCircle(tangent.position, radius * 1.8, Paint()..color = green.withAlpha(48));
            canvas.drawCircle(tangent.position, radius, Paint()..color = green);
            canvas.drawCircle(tangent.position, radius * .38, Paint()..color = topSurface);
          }
        }
        break;
      default: canvas.drawRect(full,Paint()..color=neutral);
    }
    canvas.restore();
  }
  @override bool shouldRepaint(covariant TimerShapePainter old)=>old.progress!=progress||old.style!=style||old.paletteIndex!=paletteIndex||old.highContrast!=highContrast||old.reverseOrbitDirection!=reverseOrbitDirection;
}
