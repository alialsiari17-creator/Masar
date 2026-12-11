package org.masar.focus;
import android.Manifest;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import org.json.JSONArray;
import androidx.annotation.NonNull; import io.flutter.embedding.android.FlutterActivity; import io.flutter.embedding.engine.FlutterEngine; import io.flutter.plugin.common.MethodChannel;
public class MainActivity extends FlutterActivity {
 private static final int FLOW_EXPORT_REQUEST = 4101;
 private static final int FLOW_IMPORT_REQUEST = 4102;
 private static final int FLOW_FILE_MAX_BYTES = 262144;
 private MethodChannel.Result pendingFlowFileResult;
 private String pendingFlowExportJson;
 private int pendingFlowFileRequest;
 private void launchFlowFilePicker(MethodChannel.Result result, boolean export, String json) {
  if (pendingFlowFileResult != null) { result.error("busy", "يوجد اختيار ملف مفتوح بالفعل", null); return; }
  if (export && json.getBytes(StandardCharsets.UTF_8).length > FLOW_FILE_MAX_BYTES) {
   result.error("too_large", "حجم خطة فلو يتجاوز 256 كيلوبايت", null); return;
  }
  Intent intent = new Intent(export ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT);
  intent.addCategory(Intent.CATEGORY_OPENABLE);
  if (export) {
   intent.setType("application/json");
   intent.putExtra(Intent.EXTRA_TITLE, "Masar-Flow-backup.json");
  } else {
   intent.setType("*/*");
   intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[] {"application/json", "text/plain"});
  }
  pendingFlowFileResult = result;
  pendingFlowExportJson = export ? json : null;
  pendingFlowFileRequest = export ? FLOW_EXPORT_REQUEST : FLOW_IMPORT_REQUEST;
  try {
   startActivityForResult(intent, pendingFlowFileRequest);
  } catch (Exception error) {
   pendingFlowFileResult = null;
   pendingFlowExportJson = null;
   pendingFlowFileRequest = 0;
   result.error("file_picker", error.getMessage(), null);
  }
 }
 @Override public void onActivityResult(int requestCode, int resultCode, Intent data) {
  super.onActivityResult(requestCode, resultCode, data);
  if ((requestCode != FLOW_EXPORT_REQUEST && requestCode != FLOW_IMPORT_REQUEST) || requestCode != pendingFlowFileRequest) return;
  MethodChannel.Result callback = pendingFlowFileResult;
  String exportJson = pendingFlowExportJson;
  pendingFlowFileResult = null;
  pendingFlowExportJson = null;
  pendingFlowFileRequest = 0;
  if (callback == null) return;
  Uri uri = data == null ? null : data.getData();
  if (resultCode != RESULT_OK || uri == null) {
   callback.success(requestCode == FLOW_EXPORT_REQUEST ? Boolean.FALSE : null);
   return;
  }
  try {
   if (requestCode == FLOW_EXPORT_REQUEST) {
    try (OutputStream output = getContentResolver().openOutputStream(uri, "wt")) {
     if (output == null) throw new IOException("تعذر فتح ملف النسخة للكتابة");
     output.write(exportJson.getBytes(StandardCharsets.UTF_8));
     output.flush();
    }
    callback.success(Boolean.TRUE);
   } else {
    try (InputStream input = getContentResolver().openInputStream(uri);
         ByteArrayOutputStream output = new ByteArrayOutputStream()) {
     if (input == null) throw new IOException("تعذر فتح ملف فلو للقراءة");
     byte[] buffer = new byte[8192];
     int count;
     int total = 0;
     while ((count = input.read(buffer)) != -1) {
      total += count;
      if (total > FLOW_FILE_MAX_BYTES) throw new IOException("حجم ملف فلو يتجاوز 256 كيلوبايت");
      output.write(buffer, 0, count);
     }
     callback.success(new String(output.toByteArray(), StandardCharsets.UTF_8));
    }
   }
  } catch (Exception error) {
   callback.error("file_error", error.getMessage(), null);
  }
 }
 private void service(String action){try { Intent i=new Intent(this,SessionService.class);if(action!=null)i.setAction(action);if(Build.VERSION.SDK_INT>=26)startForegroundService(i);else startService(i); }catch(Exception ignored){}}
 private void stop(){stopService(new Intent(this,SessionService.class));}
 @Override public void configureFlutterEngine(@NonNull FlutterEngine engine){super.configureFlutterEngine(engine);new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),"org.masar.focus/session").setMethodCallHandler((call,result)->{try{
 SharedPreferences p=State.prefs(this);
 switch(call.method){
 case "state": Map<String,Object> m=new HashMap<>();m.put("state",State.status(this));m.put("left",State.left(this));m.put("total",p.getLong("total",0));m.put("task",p.getString("task",""));m.put("firstStep",p.getString("firstStep",""));m.put("resumeNote",p.getString("resumeNote",""));m.put("interruptionActive",p.getLong("interruptStart",0L)>0);m.put("interruptionCount",p.getInt("interruptions",0));m.put("breakMinutes",p.getInt("breakMinutes",0));int suggestion=0;try{JSONArray h=new JSONArray(p.getString("sessionHistory","[]"));int n=Math.min(5,h.length()),sum=0;for(int j=h.length()-n;j<h.length();j++)sum+=h.optInt(j,0);if(n>0)suggestion=Math.max(1,Math.min(180,Math.round((float)sum/n)));}catch(Exception ignored){}m.put("suggestedMinutes",suggestion);m.put("visual",p.getInt("visual",0));m.put("themeIndex",p.getInt("themeIndex",0));m.put("visualSpeed",p.getInt("visualSpeed",1));m.put("reverseVisual",p.getBoolean("reverseVisual",false));m.put("reduceMotion",p.getBoolean("reduceMotion",false));m.put("highContrast",p.getBoolean("highContrast",false));m.put("startTone",p.getInt("startTone",0));m.put("endTone",p.getInt("endTone",1));m.put("haptic",p.getBoolean("haptic",true));m.put("sound",p.getInt("sound",0));m.put("tick",p.getBoolean("tick",false));m.put("focus",p.getBoolean("focus",false));m.put("interval",p.getInt("interval",0));result.success(m);break;
 case "flowList": result.success(p.getString("flowTasks","[]"));break;
 case "flowExportFile": String flowExportJson=call.argument("json");if(flowExportJson==null){result.error("invalid","خطة فلو غير صالحة",null);}else{launchFlowFilePicker(result,true,flowExportJson);}break;
 case "flowImportFile": launchFlowFilePicker(result,false,null);break;
 case "flowTemplateSave": int weekday=call.argument("weekday")==null?1:(Integer)call.argument("weekday");String templateJson=call.argument("json");if(weekday<1||weekday>7||templateJson==null){result.error("invalid","قالب فلو غير صالح",null);}else{p.edit().putString("flowTemplate_"+weekday,templateJson).apply();result.success(true);}break;
 case "flowTemplateLoad": int templateDay=call.argument("weekday")==null?1:(Integer)call.argument("weekday");result.success(p.getString("flowTemplate_"+templateDay,null));break;
 case "flowSave": String flowJson=call.argument("json");if(flowJson==null){result.error("invalid","خطة فلو غير صالحة",null);}else{p.edit().putString("flowTasks",flowJson).apply();result.success(true);}break;
 case "settings": Integer visual=call.argument("visual"),sound=call.argument("sound"),interval=call.argument("interval"),breakMinutes=call.argument("breakMinutes"),themeIndex=call.argument("themeIndex"),visualSpeed=call.argument("visualSpeed"),startTone=call.argument("startTone"),endTone=call.argument("endTone");Boolean reverseVisual=call.argument("reverseVisual"),reduceMotion=call.argument("reduceMotion"),highContrast=call.argument("highContrast"),haptic=call.argument("haptic"),tick=call.argument("tick"),focus=call.argument("focus");p.edit().putInt("visual",visual==null?0:visual).putInt("sound",sound==null?0:sound).putInt("themeIndex",themeIndex==null?0:Math.max(0,Math.min(4,themeIndex))).putInt("visualSpeed",visualSpeed==null?1:Math.max(0,Math.min(2,visualSpeed))).putBoolean("reverseVisual",reverseVisual!=null&&reverseVisual).putBoolean("reduceMotion",reduceMotion!=null&&reduceMotion).putBoolean("highContrast",highContrast!=null&&highContrast).putInt("startTone",startTone==null?0:Math.max(0,Math.min(2,startTone))).putInt("endTone",endTone==null?1:Math.max(0,Math.min(2,endTone))).putBoolean("haptic",haptic==null||haptic).putInt("interval",interval==null?0:interval).putInt("breakMinutes",breakMinutes==null?5:breakMinutes).putBoolean("tick",tick!=null&&tick).putBoolean("focus",focus!=null&&focus).commit();if(State.status(this)==State.RUNNING){Intent i=new Intent(this,SessionService.class).setAction(SessionService.ACTION_UPDATE);if(Build.VERSION.SDK_INT>=26)startForegroundService(i);else startService(i);}result.success(null);break;
 case "start": String task=call.argument("task");String firstStep=call.argument("firstStep"),resumeNote=call.argument("resumeNote");Integer mins=call.argument("minutes");if(task==null||task.trim().isEmpty()||mins==null||mins<1||mins>1440){result.error("invalid","أدخل المهمة ومدة صحيحة",null);break;}State.start(this,task,mins*60000L,firstStep,resumeNote);if(Build.VERSION.SDK_INT>=33&&checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED&&!p.getBoolean("notifAsked",false)){p.edit().putBoolean("notifAsked",true).apply();requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},7);}service(SessionService.ACTION_SESSION_START);result.success(null);break;
 case "interruptionStart":if(State.status(this)==State.RUNNING){p.edit().putLong("interruptStart",System.currentTimeMillis()).putInt("interruptions",p.getInt("interruptions",0)+1).apply();State.pause(this);stop();}result.success(null);break;
 case "interruptionEnd":long interruptedAt=p.getLong("interruptStart",0L);if(interruptedAt>0&&State.status(this)==State.PAUSED){long duration=Math.max(0,System.currentTimeMillis()-interruptedAt);p.edit().putLong("interruptedMillis",p.getLong("interruptedMillis",0L)+duration).remove("interruptStart").apply();State.resume(this);service(null);}result.success(null);break;
 case "pause":if(State.status(this)==State.RUNNING){State.pause(this);stop();}result.success(null);break;
 case "resume":if(State.status(this)==State.PAUSED && State.left(this)>0){State.resume(this);service(null);}result.success(null);break;
 case "end":State.end(this);stop();result.success(null);break;
 default:result.notImplemented();}
 }catch(Exception e){result.error("operation",e.getMessage(),null);}});if(State.status(this)==State.RUNNING)service(null);}
}
