package org.masar.focus;
import android.Manifest; import android.content.Intent; import android.content.SharedPreferences; import android.content.pm.PackageManager; import android.os.Build; import java.util.HashMap; import java.util.Map;
import androidx.annotation.NonNull; import io.flutter.embedding.android.FlutterActivity; import io.flutter.embedding.engine.FlutterEngine; import io.flutter.plugin.common.MethodChannel;
public class MainActivity extends FlutterActivity {
 private void service(){try { Intent i=new Intent(this,SessionService.class); if(Build.VERSION.SDK_INT>=26)startForegroundService(i);else startService(i); }catch(Exception ignored){}}
 private void stop(){stopService(new Intent(this,SessionService.class));}
 @Override public void configureFlutterEngine(@NonNull FlutterEngine engine){super.configureFlutterEngine(engine);new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),"org.masar.focus/session").setMethodCallHandler((call,result)->{try{
 SharedPreferences p=State.prefs(this);
 switch(call.method){
 case "state": Map<String,Object> m=new HashMap<>();m.put("state",State.status(this));m.put("left",State.left(this));m.put("total",p.getLong("total",0));m.put("task",p.getString("task",""));m.put("visual",p.getInt("visual",0));m.put("sound",p.getInt("sound",0));m.put("tick",p.getBoolean("tick",false));m.put("focus",p.getBoolean("focus",false));m.put("interval",p.getInt("interval",0));result.success(m);break;
 case "flowList": result.success(p.getString("flowTasks","[]"));break;
 case "flowSave": String flowJson=call.argument("json");if(flowJson==null){result.error("invalid","خطة فلو غير صالحة",null);}else{p.edit().putString("flowTasks",flowJson).apply();result.success(true);}break;
 case "settings": Integer visual=call.argument("visual"),sound=call.argument("sound"),interval=call.argument("interval");Boolean tick=call.argument("tick"),focus=call.argument("focus");p.edit().putInt("visual",visual==null?0:visual).putInt("sound",sound==null?0:sound).putInt("interval",interval==null?0:interval).putBoolean("tick",tick!=null&&tick).putBoolean("focus",focus!=null&&focus).commit();if(State.status(this)==State.RUNNING){Intent i=new Intent(this,SessionService.class).setAction(SessionService.ACTION_UPDATE);if(Build.VERSION.SDK_INT>=26)startForegroundService(i);else startService(i);}result.success(null);break;
 case "start": String task=call.argument("task");Integer mins=call.argument("minutes");if(task==null||task.trim().isEmpty()||mins==null||mins<1||mins>1440){result.error("invalid","أدخل المهمة ومدة صحيحة",null);break;}State.start(this,task,mins*60000L);if(Build.VERSION.SDK_INT>=33&&checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED&&!p.getBoolean("notifAsked",false)){p.edit().putBoolean("notifAsked",true).apply();requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},7);}service();result.success(null);break;
 case "pause":if(State.status(this)==State.RUNNING){State.pause(this);stop();}result.success(null);break;
 case "resume":if(State.status(this)==State.PAUSED && State.left(this)>0){State.resume(this);service();}result.success(null);break;
 case "end":State.end(this);stop();result.success(null);break;
 default:result.notImplemented();}
 }catch(Exception e){result.error("operation",e.getMessage(),null);}});if(State.status(this)==State.RUNNING)service();}
}
