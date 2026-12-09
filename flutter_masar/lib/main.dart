import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const ink = Color(0xFF14202B);
const canvasColor = Color(0xFFF3F5F2);
const panelColor = Color(0xFF17252F);
const mint = Color(0xFFB7F36B);
const muted = Color(0xFF87949B);
const shapeNames = <String>[
  'الدائرة الدقيقة',
  'الحلقات المتتابعة',
  'نقاط المسار',
  'حلقتان متداخلتان',
  'مقياس الوقت',
  'الشمعة',
  'الامتلاء الناعم',
  'القطاعات',
  'النبض الدائري',
  'الخطوط المتدرجة',
];

String clock(int milliseconds) {
  final seconds = math.max(0, milliseconds) ~/ 1000;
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

void main() => runApp(const MasarApp());

class MasarApp extends StatelessWidget {
  const MasarApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Masar',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF678E50),
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: canvasColor,
          fontFamily: 'sans-serif',
          textTheme: const TextTheme(
            bodyMedium: TextStyle(color: ink),
            titleMedium: TextStyle(color: ink, fontWeight: FontWeight.w700),
          ),
        ),
        home: const HomeScreen(),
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
  Timer? _completionSync;
  bool _loaded = false;
  bool _syncing = false;
  bool _syncAgain = false;
  int _state = 0;
  int _left = 0;
  int _total = 0;
  int _visual = 0;
  int _sound = 0;
  bool _tick = false;
  bool _focus = false;
  String _activeTask = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_syncFromEngine());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_syncFromEngine());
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
      setState(() {
        _state = nextState;
        _left = nextLeft;
        _total = nextTotal;
        _activeTask = data['task'] as String? ?? '';
        if (!_loaded) {
          _visual = (data['visual'] as int? ?? 0).clamp(0, 9).toInt();
          _sound = (data['sound'] as int? ?? 0).clamp(0, 2).toInt();
          _tick = data['tick'] as bool? ?? false;
          _focus = data['focus'] as bool? ?? false;
          _task.text = _activeTask;
          if (nextTotal > 0) _minutes.text = '${nextTotal ~/ 60000}';
          _interval.text = '${data['interval'] ?? 0}';
        }
        _loaded = true;
      });
      _completionSync?.cancel();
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
        'visual': _visual,
        'sound': _sound,
        'tick': _tick,
        'focus': _focus,
        'interval': (int.tryParse(_interval.text) ?? 0).clamp(0, 1440).toInt(),
      });

  Future<bool> _beginSession() async {
    final task = _task.text.trim();
    final duration = int.tryParse(_minutes.text);
    if (task.isEmpty || duration == null || duration < 1 || duration > 1440) {
      _showMessage('أدخل المهمة ومدة بين 1 و1440 دقيقة');
      return false;
    }
    if (!await _saveSettings()) return false;
    return _invoke('start', {'task': task, 'minutes': duration});
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
              controller: _task,
              textInputAction: TextInputAction.next,
              decoration: _inputDecoration('ما الذي تريد إنجازه؟', Icons.edit_note_rounded),
            ),
            const SizedBox(height: 14),
            TextField(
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
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('ابدأ التركيز'),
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

  Future<void> _openPreferences() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, updateSheet) => _sheetFrame(
          context: sheetContext,
          title: 'تجربة المؤقت',
          subtitle: 'عدّل التفاصيل بالطريقة التي تناسبك',
          children: [
            const SizedBox(height: 20),
            DropdownButtonFormField<int>(
              value: _visual,
              decoration: _inputDecoration('شكل المؤقت', Icons.blur_circular_rounded),
              items: List.generate(shapeNames.length, (index) => DropdownMenuItem(
                value: index,
                child: Text(shapeNames[index]),
              )),
              onChanged: (value) {
                if (value == null) return;
                updateSheet(() => _visual = value);
                unawaited(_saveSettings());
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تكتكة كل ثانية'),
              subtitle: const Text('اختيارية ويمكن إيقافها'),
              value: _tick,
              onChanged: (value) {
                updateSheet(() => _tick = value);
                unawaited(_saveSettings());
              },
            ),
            const Divider(height: 1),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('وضع التركيز'),
              subtitle: const Text('تأكيد عند الرجوع، والخروج متاح دائمًا'),
              value: _focus,
              onChanged: (value) {
                updateSheet(() => _focus = value);
                unawaited(_saveSettings());
              },
            ),
            const Divider(height: 1),
            const SizedBox(height: 14),
            TextField(
              controller: _interval,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration('تذكير دوري بالدقائق، صفر لإيقافه', Icons.notifications_active_outlined),
              onSubmitted: (_) => _saveSettings(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _sound,
              decoration: _inputDecoration('نغمة التذكير', Icons.graphic_eq_rounded),
              items: const [
                DropdownMenuItem(value: 0, child: Text('صفير قصير')),
                DropdownMenuItem(value: 1, child: Text('جرس')),
                DropdownMenuItem(value: 2, child: Text('نغمة رقمية')),
              ],
              onChanged: (value) {
                if (value == null) return;
                updateSheet(() => _sound = value);
                unawaited(_saveSettings());
              },
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await _saveSettings();
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('حفظ الإعدادات'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'قد تؤثر إعدادات البطارية والإشعارات في استمرار الصوت بالخلفية. وضع التركيز لا يمنع المكالمات أو أزرار النظام.',
              style: TextStyle(color: muted, fontSize: 12, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetFrame({
    required BuildContext context,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .9),
      padding: EdgeInsets.fromLTRB(22, 10, 22, 22 + bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: const Color(0xFFDCE2DD), borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 21),
            Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 5),
            Text(subtitle, style: const TextStyle(color: muted, fontSize: 14)),
            ...children,
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: const Color(0xFF72846C)),
        filled: true,
        fillColor: const Color(0xFFF5F7F4),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFE4E9E3))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF7D9C68), width: 1.5)),
      );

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
        title: const Text('مغادرة جلسة التركيز؟'),
        content: const Text('يمكنك المتابعة أو إيقاف المؤقت والخروج. لا يمنع التطبيق أزرار النظام.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'stay'), child: const Text('متابعة')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'pause'), child: const Text('إيقاف مؤقت والخروج')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, 'exit'), child: const Text('خروج فوري')),
        ],
      ),
    );
    if (choice == 'pause') await _invoke('pause');
    return choice == 'pause' || choice == 'exit';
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
            child: const Icon(Icons.hourglass_bottom_rounded, color: mint, size: 25),
          ),
          const SizedBox(width: 12),
          const Expanded(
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
            icon: const Icon(Icons.tune_rounded),
            style: IconButton.styleFrom(backgroundColor: const Color(0xFFE6EBE3), foregroundColor: ink),
          ),
        ],
      );

  Widget _timerPanel() => Container(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(
            colors: [Color(0xFF182630), Color(0xFF20353A)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x19202E2A), blurRadius: 26, offset: Offset(0, 12)),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('مساحة تركيزك', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: const Color(0x22FFFFFF), borderRadius: BorderRadius.circular(30)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 7, height: 7, decoration: const BoxDecoration(color: mint, shape: BoxShape.circle)),
                      const SizedBox(width: 7),
                      Text(_statusLabel, style: const TextStyle(color: Color(0xFFE4EBDD), fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SmoothTimerFace(
              leftMilliseconds: _left,
              totalMilliseconds: _total,
              running: _state == 1,
              visual: _visual,
            ),
            Text(
              _activeTask.isEmpty ? 'ابدأ من الشيء الأهم' : _activeTask,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              _state == 1 ? 'ثانية بعد ثانية، بخطوات ثابتة' : 'دقيقة واحدة تكفي لتبدأ',
              style: const TextStyle(color: Color(0xFFB9C5C2), fontSize: 12),
            ),
            const SizedBox(height: 20),
            _controls(),
          ],
        ),
      );

  Widget _controls() {
    if (_state == 0 || _state == 3) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _openSetup,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('اضبط جلسة'),
          style: FilledButton.styleFrom(
            backgroundColor: mint,
            foregroundColor: ink,
            padding: const EdgeInsets.symmetric(vertical: 15),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          ),
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => _invoke(_state == 1 ? 'pause' : 'resume'),
            icon: Icon(_state == 1 ? Icons.pause_rounded : Icons.play_arrow_rounded),
            label: Text(_state == 1 ? 'إيقاف مؤقت' : 'استئناف'),
            style: FilledButton.styleFrom(
              backgroundColor: mint,
              foregroundColor: ink,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _invoke('end'),
            icon: const Icon(Icons.stop_rounded),
            label: const Text('إنهاء'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0x667F9291)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => WillPopScope(
        onWillPop: _handleBack,
        child: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
              children: [
                _header(),
                const SizedBox(height: 20),
                const Text('خُذ وقتك، وابدأ بهدوء', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 5),
                const Text('مساحة بسيطة لعملٍ واحد في كل مرة', style: TextStyle(fontSize: 13, color: muted)),
                const SizedBox(height: 18),
                _timerPanel(),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                  child: const Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 18, color: Color(0xFF748D66)),
                      SizedBox(width: 10),
                      Expanded(child: Text('يتابع المؤقت الوقت الفعلي ويُحدّث الحلقة بسلاسة', style: TextStyle(color: Color(0xFF627068), fontSize: 12))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _completionSync?.cancel();
    _task.dispose();
    _minutes.dispose();
    _interval.dispose();
    super.dispose();
  }
}

class SmoothTimerFace extends StatefulWidget {
  const SmoothTimerFace({
    super.key,
    required this.leftMilliseconds,
    required this.totalMilliseconds,
    required this.running,
    required this.visual,
  });

  final int leftMilliseconds;
  final int totalMilliseconds;
  final bool running;
  final int visual;

  @override
  State<SmoothTimerFace> createState() => _SmoothTimerFaceState();
}

class _SmoothTimerFaceState extends State<SmoothTimerFace> with SingleTickerProviderStateMixin {
  late final AnimationController _frame;
  final Stopwatch _elapsed = Stopwatch();
  late int _anchor;

  @override
  void initState() {
    super.initState();
    _anchor = math.max(0, widget.leftMilliseconds).toInt();
    _frame = AnimationController(vsync: this, duration: const Duration(seconds: 1));
    if (widget.running) {
      _elapsed.start();
      _frame.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant SmoothTimerFace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leftMilliseconds != oldWidget.leftMilliseconds || widget.running != oldWidget.running) {
      _anchor = math.max(0, widget.leftMilliseconds).toInt();
      _elapsed
        ..stop()
        ..reset();
      if (widget.running) {
        _elapsed.start();
        _frame.repeat();
      } else {
        _frame
          ..stop()
          ..value = 0;
      }
    }
  }

  int get _remaining => widget.running
      ? remainingAt(_anchor, _elapsed.elapsedMilliseconds)
      : math.max(0, _anchor).toInt();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 250,
        child: AnimatedBuilder(
          animation: _frame,
          builder: (context, child) {
            final left = _remaining;
            final progress = progressOf(widget.totalMilliseconds, left);
            final time = clock(left);
            return Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: TimerShapePainter(progress: progress, style: widget.visual),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('الوقت المتبقي', style: TextStyle(color: Color(0xFFB8C5C2), fontSize: 12)),
                    const SizedBox(height: 9),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(begin: const Offset(0, .22), end: Offset.zero).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Text(
                        time,
                        key: ValueKey<String>(time),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.running ? 'جلسة نشطة' : 'جاهز عندما تكون أنت',
                      style: const TextStyle(color: Color(0xFFB8C5C2), fontSize: 11),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      );

  @override
  void dispose() {
    _elapsed.stop();
    _frame.dispose();
    super.dispose();
  }
}

class TimerShapePainter extends CustomPainter {
  const TimerShapePainter({required this.progress, required this.style});

  final double progress;
  final int style;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width * .34, size.height * .37).toDouble();
    final p = progress.clamp(0.0, 1.0).toDouble();
    final track = Paint()
      ..color = const Color(0x3EFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final active = Paint()
      ..color = mint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    void drawArc(double r, double fraction, double width) {
      final rect = Rect.fromCircle(center: center, radius: r);
      track.strokeWidth = width;
      active.strokeWidth = width;
      canvas.drawCircle(center, r, track);
      if (fraction > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, active);
    }

    switch (style.clamp(0, 9)) {
      case 0:
        drawArc(radius, p, 7);
        break;
      case 1:
        drawArc(radius, p, 4);
        drawArc(radius * .77, 1 - p, 3);
        break;
      case 2:
        for (int i = 0; i < 48; i++) {
          final angle = -math.pi / 2 + math.pi * 2 * i / 48;
          final dot = center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
          canvas.drawCircle(dot, 2.1, Paint()..color = i / 48 < p ? mint : const Color(0x66FFFFFF));
        }
        break;
      case 3:
        drawArc(radius, p, 5);
        drawArc(radius * .74, p, 4);
        drawArc(radius * .48, p, 3);
        break;
      case 4:
        for (int i = 0; i < 60; i++) {
          final angle = -math.pi / 2 + math.pi * 2 * i / 60;
          final major = i % 5 == 0;
          final inner = radius * (major ? .82 : .89);
          final outer = radius * .98;
          final start = center + Offset(math.cos(angle) * inner, math.sin(angle) * inner);
          final end = center + Offset(math.cos(angle) * outer, math.sin(angle) * outer);
          canvas.drawLine(start, end, Paint()
            ..color = i / 60 < p ? mint : const Color(0x66FFFFFF)
            ..strokeWidth = major ? 2.2 : 1.2
            ..strokeCap = StrokeCap.round);
        }
        drawArc(radius * .72, p, 3);
        break;
      case 5:
        final body = RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: radius * .62, height: radius * 1.45),
          const Radius.circular(15),
        );
        canvas.drawRRect(body, Paint()
          ..color = const Color(0x66FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
        canvas.save();
        canvas.clipRRect(body);
        final fillHeight = body.height * p;
        canvas.drawRect(Rect.fromLTWH(body.left, body.bottom - fillHeight, body.width, fillHeight), Paint()..color = mint.withOpacity(.78));
        canvas.restore();
        final flame = Path()
          ..moveTo(center.dx, body.top - radius * .28)
          ..cubicTo(center.dx + radius * .19, body.top - radius * .08, center.dx + radius * .1, body.top + radius * .03, center.dx, body.top + radius * .04)
          ..cubicTo(center.dx - radius * .12, body.top + radius * .01, center.dx - radius * .19, body.top - radius * .09, center.dx, body.top - radius * .28)
          ..close();
        canvas.drawPath(flame, Paint()..color = const Color(0xFFFFC66D));
        break;
      case 6:
        final circle = Rect.fromCircle(center: center, radius: radius * .78);
        canvas.drawCircle(center, radius * .78, Paint()..color = const Color(0x1FFFFFFF));
        canvas.save();
        canvas.clipPath(Path()..addOval(circle));
        final height = circle.height * p;
        canvas.drawRect(Rect.fromLTWH(circle.left, circle.bottom - height, circle.width, height), Paint()..color = mint.withOpacity(.82));
        canvas.restore();
        canvas.drawCircle(center, radius * .78, Paint()
          ..color = const Color(0x7EFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
        break;
      case 7:
        for (int i = 0; i < 24; i++) {
          final angle = -math.pi / 2 + math.pi * 2 * i / 24;
          final start = center + Offset(math.cos(angle) * radius * .88, math.sin(angle) * radius * .88);
          final end = center + Offset(math.cos(angle) * radius * 1.02, math.sin(angle) * radius * 1.02);
          canvas.drawLine(start, end, Paint()
            ..color = i / 24 < p ? mint : const Color(0x55FFFFFF)
            ..strokeWidth = 2.8
            ..strokeCap = StrokeCap.round);
        }
        break;
      case 8:
        drawArc(radius, p, 6);
        drawArc(radius * .62, p, 4);
        drawArc(radius * .27, p, 3);
        canvas.drawCircle(center, radius * .08, Paint()..color = mint.withOpacity(.8));
        break;
      case 9:
        for (int i = 0; i < 20; i++) {
          final angle = -math.pi / 2 + math.pi * 2 * i / 20;
          final direction = Offset(math.cos(angle), math.sin(angle));
          final inner = center + direction * (radius * .74);
          final outer = center + direction * (radius * (i % 2 == 0 ? .96 : .88));
          canvas.drawLine(inner, outer, Paint()
            ..color = i / 20 < p ? mint : const Color(0x66FFFFFF)
            ..strokeWidth = i % 2 == 0 ? 3 : 2
            ..strokeCap = StrokeCap.round);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant TimerShapePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.style != style;
}
