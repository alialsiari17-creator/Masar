import 'dart:async';
import 'dart:convert';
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
  'دائرة تتمدد من المركز',
  'الشمعة',
  'الامتلاء الناعم',
  'الساعة الرملية',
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


class FlowTask {
  const FlowTask({required this.title, required this.startMinute, required this.endMinute});
  final String title; final int startMinute; final int endMinute;
  Map<String, Object> toJson() => {'title': title, 'startMinute': startMinute, 'endMinute': endMinute};
  factory FlowTask.fromJson(Map<String, dynamic> json) => FlowTask(
    title: (json['title'] as String? ?? '').trim(),
    startMinute: (json['startMinute'] as num? ?? 0).toInt(),
    endMinute: (json['endMinute'] as num? ?? 0).toInt());
}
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
String formatFlowMinute(int m) => '${(m~/60).toString().padLeft(2,'0')}:${(m%60).toString().padLeft(2,'0')}';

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
  Timer? _flowTimer;
  List<FlowTask> _flowTasks = [];
  DateTime _flowNow = DateTime.now();
  bool _fullScreen = false;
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
    unawaited(_loadFlowTasks());
    _flowTimer=Timer.periodic(const Duration(seconds:1), (_) => _refreshFlow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) { unawaited(_syncFromEngine()); _refreshFlow(); }
  }


  Future<void> _loadFlowTasks() async {
    try {
      final raw=await _bridge.invokeMethod<String>('flowList'); final decoded=jsonDecode(raw??'[]');
      if(!mounted||decoded is! List)return;
      final tasks=decoded.whereType<Map>().map((e)=>FlowTask.fromJson(Map<String,dynamic>.from(e))).toList();
      if(validFlowTasks(tasks))setState(()=>_flowTasks=tasks);
    } on PlatformException { if(mounted)_showMessage('تعذر تحميل مهام فلو المحفوظة'); }
      on MissingPluginException { if(mounted)_showMessage('حدّث التطبيق لاستخدام فلو'); }
      on FormatException { if(mounted)setState(()=>_flowTasks=[]); }
  }
  Future<void> _saveFlowTasks(List<FlowTask> tasks) async {
    try {
      await _bridge.invokeMethod<void>('flowSave',{'json':jsonEncode(tasks.map((t)=>t.toJson()).toList())});
      if(mounted)setState(()=>_flowTasks=[...tasks]);
    } on PlatformException { if(mounted)_showMessage('تعذر حفظ خطة فلو على هذا الجهاز'); }
      on MissingPluginException { if(mounted)_showMessage('حدّث التطبيق لاستخدام فلو'); }
  }
  void _refreshFlow(){if(mounted)setState(()=>_flowNow=DateTime.now());}
  Future<void> _openFlowEditor() async {
    final controller=TextEditingController(); var start=TimeOfDay.now();
    if(start.hour*60+start.minute>=1380)start=const TimeOfDay(hour:22,minute:0);
    var end=TimeOfDay(hour:start.hour+1,minute:start.minute);
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,backgroundColor:Colors.transparent,
      builder:(sc)=>StatefulBuilder(builder:(sc,refresh)=>SafeArea(child:Container(
        constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(sc).height*.88),
        decoration:const BoxDecoration(color:Colors.white,borderRadius:BorderRadius.vertical(top:Radius.circular(28))),
        child:SingleChildScrollView(padding:EdgeInsets.fromLTRB(20,18,20,20+MediaQuery.viewInsetsOf(sc).bottom),
          child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Text('خطة فلو اليومية',textAlign:TextAlign.right,style:TextStyle(fontSize:22,fontWeight:FontWeight.w800,color:ink)),
            const SizedBox(height:5),const Text('أضف مهامًا بوقت بداية ونهاية، من دون تداخل.',textAlign:TextAlign.right,style:TextStyle(color:muted,fontSize:13)),
            const SizedBox(height:14),TextField(controller:controller,decoration:_inputDecoration('اسم المهمة',Icons.task_alt_rounded)),
            Row(children:[
              Expanded(child:OutlinedButton(onPressed:()async{final v=await showTimePicker(context:sc,initialTime:start);if(v!=null)refresh(()=>start=v);},child:Text('من ${formatFlowMinute(start.hour*60+start.minute)}'))),
              const SizedBox(width:8),Expanded(child:OutlinedButton(onPressed:()async{final v=await showTimePicker(context:sc,initialTime:end);if(v!=null)refresh(()=>end=v);},child:Text('إلى ${formatFlowMinute(end.hour*60+end.minute)}'))),
            ]),
            FilledButton.icon(onPressed:()async{
              final title=controller.text.trim();final task=FlowTask(title:title,startMinute:start.hour*60+start.minute,endMinute:end.hour*60+end.minute);
              final updated=[..._flowTasks,task]..sort((a,b)=>a.startMinute.compareTo(b.startMinute));
              if(title.isEmpty){_showMessage('اكتب اسم المهمة أولًا');return;}
              if(!validFlowTasks(updated)){_showMessage('تحقق من الوقت: النهاية بعد البداية، ومن دون تداخل');return;}
              await _saveFlowTasks(updated);controller.clear();if(sc.mounted)refresh((){});
            },icon:const Icon(Icons.add_rounded),label:const Text('إضافة إلى فلو'),style:FilledButton.styleFrom(backgroundColor:ink,foregroundColor:Colors.white)),
            if(_flowTasks.isEmpty)const Padding(padding:EdgeInsets.all(14),child:Text('لم تضف مهامًا لهذا اليوم بعد',textAlign:TextAlign.center,style:TextStyle(color:muted)))
            else ..._flowTasks.asMap().entries.map((e)=>ListTile(contentPadding:EdgeInsets.zero,
              title:Text(e.value.title,textAlign:TextAlign.right),subtitle:Text('${formatFlowMinute(e.value.startMinute)} – ${formatFlowMinute(e.value.endMinute)}',textAlign:TextAlign.right),
              leading:IconButton(tooltip:'حذف المهمة',icon:const Icon(Icons.delete_outline_rounded),onPressed:()async{final list=[..._flowTasks]..removeAt(e.key);await _saveFlowTasks(list);if(sc.mounted)refresh((){});}))),
            TextButton(onPressed:()=>Navigator.of(sc).pop(),child:const Text('تم')),
          ]))))));
    controller.dispose();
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
          _visual = (data['visual'] as int? ?? 0).clamp(0, 3).toInt();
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

  Widget _flowPanel() {
    final s=resolveFlow(_flowTasks,_flowNow.hour*60+_flowNow.minute);
    Widget slot(String label,FlowTask? task,{bool active=false})=>Container(constraints:const BoxConstraints(minHeight:92),padding:const EdgeInsets.symmetric(horizontal:7,vertical:10),
      decoration:BoxDecoration(color:active?const Color(0xFF172B33):Colors.white,borderRadius:BorderRadius.circular(17),border:Border.all(color:active?mint:const Color(0xFFE6EBE5),width:active?1.5:1)),
      child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Text(label,textAlign:TextAlign.center,style:TextStyle(fontSize:10,color:active?mint:muted,fontWeight:FontWeight.w700)),const SizedBox(height:5),
        Text(task?.title??'—',maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:TextStyle(fontSize:active?12:11,color:active?Colors.white:ink,fontWeight:FontWeight.w700,height:1.25)),
        if(task!=null)...[const SizedBox(height:4),Text('${formatFlowMinute(task.startMinute)}–${formatFlowMinute(task.endMinute)}',style:TextStyle(fontSize:9,color:active?const Color(0xFFD1DDD5):muted))]]));
    return Container(padding:const EdgeInsets.fromLTRB(13,13,13,14),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(23)),child:Column(children:[
      Row(children:[const Expanded(child:Text('فلو | خطة اليوم',style:TextStyle(color:ink,fontSize:16,fontWeight:FontWeight.w800))),TextButton.icon(onPressed:_openFlowEditor,icon:const Icon(Icons.edit_calendar_rounded,size:17),label:const Text('إدارة'))]),
      Row(children:[Expanded(child:slot('السابقة',s.previous)),const SizedBox(width:5),Expanded(child:slot('الحالية',s.current,active:true)),const SizedBox(width:5),Expanded(child:slot('التالية',s.next))]),
      const SizedBox(height:7),Text(_flowTasks.isEmpty?'أضف مهام اليوم لتنتقل بينها تلقائيًا حسب الوقت':'تتغير المهمة الحالية تلقائيًا مع وقت الجهاز',textAlign:TextAlign.center,style:const TextStyle(color:muted,fontSize:11))]));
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

  Widget _timerPanel(double screenHeight) {
    final h=(screenHeight*(_fullScreen ? .62 : .53)).clamp(230.0,_fullScreen?560.0:470.0).toDouble();
    return Container(padding:const EdgeInsets.fromLTRB(16,14,16,18),decoration:BoxDecoration(
      borderRadius:BorderRadius.circular(30),gradient:const LinearGradient(colors:[Color(0xFF10212B),Color(0xFF1D363B),Color(0xFF17302F)],begin:Alignment.topRight,end:Alignment.bottomLeft),
      boxShadow:const [BoxShadow(color:Color(0x1C14202B),blurRadius:24,offset:Offset(0,10))]),
      child:Column(children:[
        Row(children:[const Expanded(child:Text('مساحة تركيزك',style:TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w700))),
          Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:7),decoration:BoxDecoration(color:const Color(0x22FFFFFF),borderRadius:BorderRadius.circular(30)),
            child:Row(mainAxisSize:MainAxisSize.min,children:[Container(width:7,height:7,decoration:const BoxDecoration(color:mint,shape:BoxShape.circle)),const SizedBox(width:6),Text(_statusLabel,style:const TextStyle(color:Color(0xFFE4EBDD),fontSize:10))])),
          IconButton(tooltip:_fullScreen?'عودة':'تكبير الشكل',onPressed:()=>setState(()=>_fullScreen=!_fullScreen),icon:Icon(_fullScreen?Icons.close_fullscreen_rounded:Icons.open_in_full_rounded,color:Colors.white,size:21),visualDensity:VisualDensity.compact)]),
        const SizedBox(height:6),SmoothTimerFace(leftMilliseconds:_left,totalMilliseconds:_total,running:_state==1,visual:_visual,shapeHeight:h),
        const SizedBox(height:4),Text(_activeTask.isEmpty?'ابدأ من الشيء الأهم':_activeTask,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w700)),
        const SizedBox(height:4),Text(_state==1?'ثانية بعد ثانية، بخطوات ثابتة':'دقيقة واحدة تكفي لتبدأ',style:const TextStyle(color:Color(0xFFB9C5C2),fontSize:12)),
      ]));
  }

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
              foregroundColor: ink,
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
  Widget build(BuildContext context) => PopScope(canPop:!_focus||_state!=1,onPopInvokedWithResult:(didPop,result){if(!didPop)unawaited(_confirmAndLeave());},child:Scaffold(
    body:SafeArea(child:Column(children:[Padding(padding:const EdgeInsets.fromLTRB(18,4,18,8),child:_header()),Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(18,0,18,18),children:[
      if(!_fullScreen)...[const Text('خُذ وقتك، وابدأ بهدوء',style:TextStyle(fontSize:22,fontWeight:FontWeight.w800,color:ink)),const SizedBox(height:4),const Text('مساحة بسيطة لعملٍ واحد في كل مرة',style:TextStyle(fontSize:13,color:muted)),const SizedBox(height:13)],
      _timerPanel(MediaQuery.sizeOf(context).height),if(!_fullScreen)...[const SizedBox(height:14),_flowPanel(),const SizedBox(height:12),Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(17)),child:const Text('الأزرار في مساحة آمنة فوق شريط النظام',textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:12)))]
    ]))])),bottomNavigationBar:SafeArea(top:false,minimum:const EdgeInsets.only(bottom:4),child:Container(padding:const EdgeInsets.fromLTRB(18,8,18,10),color:canvasColor,child:_controls()))));

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _completionSync?.cancel();
    _flowTimer?.cancel();
    _task.dispose();
    _minutes.dispose();
    _interval.dispose();
    super.dispose();
  }
}

class SmoothTimerFace extends StatefulWidget {
  const SmoothTimerFace({super.key,required this.leftMilliseconds,required this.totalMilliseconds,required this.running,required this.visual,required this.shapeHeight});
  final int leftMilliseconds,totalMilliseconds;final bool running;final int visual;final double shapeHeight;
  @override State<SmoothTimerFace> createState()=>_SmoothTimerFaceState();
}
class _SmoothTimerFaceState extends State<SmoothTimerFace> with SingleTickerProviderStateMixin {
  late final AnimationController _frame;final Stopwatch _elapsed=Stopwatch();late int _anchor;
  @override void initState(){super.initState();_anchor=math.max(0,widget.leftMilliseconds).toInt();_frame=AnimationController(vsync:this,duration:const Duration(seconds:1));if(widget.running){_elapsed.start();_frame.repeat();}}
  @override void didUpdateWidget(covariant SmoothTimerFace old){super.didUpdateWidget(old);if(widget.leftMilliseconds!=old.leftMilliseconds||widget.running!=old.running){_anchor=math.max(0,widget.leftMilliseconds).toInt();_elapsed..stop()..reset();if(widget.running){_elapsed.start();_frame.repeat();}else{_frame..stop()..value=0;}}}
  int get _remaining=>widget.running?remainingAt(_anchor,_elapsed.elapsedMilliseconds):math.max(0,_anchor).toInt();
  @override Widget build(BuildContext context)=>SizedBox(height:widget.shapeHeight+100,child:AnimatedBuilder(animation:_frame,builder:(context,child){final left=_remaining;final p=progressOf(widget.totalMilliseconds,left);final time=clock(left);return Column(children:[
    const Text('الوقت المتبقي',style:TextStyle(color:Color(0xFFB8C5C2),fontSize:11)),const SizedBox(height:3),
    AnimatedSwitcher(duration:const Duration(milliseconds:180),child:Text(time,key:ValueKey<String>(time),textDirection:TextDirection.ltr,style:TextStyle(color:Colors.white,fontSize:MediaQuery.sizeOf(context).width<360?34:40,fontWeight:FontWeight.w700,fontFeatures:const[FontFeature.tabularFigures()],letterSpacing:1.2))),
    const SizedBox(height:7),SizedBox(height:widget.shapeHeight,width:double.infinity,child:CustomPaint(painter:TimerShapePainter(progress:p,style:widget.visual)))]);}));
  @override void dispose(){_elapsed.stop();_frame.dispose();super.dispose();}
}
class TimerShapePainter extends CustomPainter {
  const TimerShapePainter({required this.progress,required this.style});final double progress;final int style;
  @override void paint(Canvas canvas,Size size){final c=Offset(size.width/2,size.height/2);final r=math.min(size.width*.46,size.height*.46).toDouble();final p=progress.clamp(0.0,1.0).toDouble();final line=Paint()..color=const Color(0xA8DDE8DF)..style=PaintingStyle.stroke..strokeWidth=2.2..isAntiAlias=true;
    switch(style.clamp(0,3)){
      case 0: final rr=r*(.16+.84*p);final paint=Paint()..isAntiAlias=true..shader=const RadialGradient(colors:[Color(0xFFE4FFB2),Color(0xFFB7F36B),Color(0xFF75B86E)],stops:[0,.68,1]).createShader(Rect.fromCircle(center:c,radius:rr));canvas.drawCircle(c,rr,paint);break;
      case 1: final body=RRect.fromRectAndRadius(Rect.fromCenter(center:c,width:r*.78,height:r*1.55),Radius.circular(r*.12));canvas.drawRRect(body,Paint()..color=const Color(0x18FFFFFF));final remaining=1-p,hh=body.height*remaining,top=body.bottom-hh;canvas.save();canvas.clipRRect(body);if(hh>0){final wax=Rect.fromLTRB(body.left,top,body.right,body.bottom);canvas.drawRect(wax,Paint()..shader=const LinearGradient(colors:[Color(0xFFD8FF9E),Color(0xFF9FE36B),Color(0xFF6FB976)]).createShader(wax));}canvas.restore();canvas.drawRRect(body,line);if(remaining>.015){final fy=top-r*.11;final flame=Path()..moveTo(c.dx,fy-r*.19)..cubicTo(c.dx+r*.17,fy-r*.02,c.dx+r*.1,fy+r*.12,c.dx,fy+r*.13)..cubicTo(c.dx-r*.12,fy+r*.10,c.dx-r*.17,fy-r*.02,c.dx,fy-r*.19)..close();canvas.drawPath(flame,Paint()..color=const Color(0xFFFFC66D));}break;
      case 2: final rr=r*.88,rect=Rect.fromCircle(center:c,radius:rr);canvas.drawCircle(c,rr,Paint()..color=const Color(0x18FFFFFF));canvas.save();canvas.clipPath(Path()..addOval(rect));final h=rect.height*p;if(h>0){final liquid=Rect.fromLTWH(rect.left,rect.bottom-h,rect.width,h);canvas.drawRect(liquid,Paint()..shader=const LinearGradient(colors:[Color(0xFFD9FFA1),Color(0xFF8CDB80)]).createShader(liquid));}canvas.restore();canvas.drawCircle(c,rr,line);break;
      case 3: final w=r*.72,h=r*1.62,t=c.dy-h/2,b=c.dy+h/2,l=c.dx-w/2,rt=c.dx+w/2;final hour=Path()..moveTo(l,t)..lineTo(rt,t)..cubicTo(rt,t+h*.24,c.dx+w*.12,c.dy-h*.10,c.dx,c.dy)..cubicTo(c.dx-w*.12,c.dy+h*.10,l,b-h*.24,l,b)..lineTo(rt,b)..cubicTo(rt,b-h*.24,c.dx+w*.12,c.dy+h*.10,c.dx,c.dy)..cubicTo(c.dx-w*.12,c.dy-h*.10,l,t+h*.24,l,t)..close();canvas.save();canvas.clipPath(hour);final depth=h*.5*(1-p);if(depth>0){final half=w*.5*(1-p),y=t+depth;final sand=Path()..moveTo(l,t)..lineTo(rt,t)..lineTo(c.dx+half,y)..lineTo(c.dx-half,y)..close();canvas.drawPath(sand,Paint()..color=mint.withOpacity(.86));}if(p>0){final half=w*.5*p,y=b-h*.5*p;final sand=Path()..moveTo(l,b)..lineTo(rt,b)..lineTo(c.dx+half,y)..lineTo(c.dx-half,y)..close();canvas.drawPath(sand,Paint()..color=const Color(0xFFFFC66D));if(p<.985)canvas.drawRect(Rect.fromCenter(center:c,width:2.2,height:r*.17),Paint()..color=const Color(0xFFFFE39C));}canvas.restore();canvas.drawPath(hour,line);break;
    }
  }
  @override bool shouldRepaint(covariant TimerShapePainter old)=>old.progress!=progress||old.style!=style;
}
