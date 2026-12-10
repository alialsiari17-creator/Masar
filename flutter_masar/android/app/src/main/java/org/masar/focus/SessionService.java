package org.masar.focus;
import android.app.*;import android.content.*;import android.content.pm.ServiceInfo;import android.media.*;import android.os.*;

public class SessionService extends Service {
    public static final String ACTION_UPDATE="org.masar.focus.UPDATE";
    public static final String ACTION_SESSION_START="org.masar.focus.SESSION_START";
    private final Handler handler=new Handler(Looper.getMainLooper()); private ToneGenerator tone; private AudioManager audio; private AudioFocusRequest request; private boolean focused; private boolean focusRequested;
    private final Runnable finishTone=()->{if(tone!=null)tone.stopTone();abandonFocus();};
    private final AudioManager.OnAudioFocusChangeListener focusListener=change->{if(change<=0)stopSound();else if(focusRequested)focused=true;};
    @Override public void onCreate(){super.onCreate();audio=(AudioManager)getSystemService(AUDIO_SERVICE);try{tone=new ToneGenerator(AudioManager.STREAM_MUSIC,42);}catch(Exception ignored){}
      NotificationManager nm=(NotificationManager)getSystemService(NOTIFICATION_SERVICE);nm.createNotificationChannel(new NotificationChannel("masar_session","جلسة التركيز",NotificationManager.IMPORTANCE_LOW));
      Intent open=new Intent(this,MainActivity.class);PendingIntent pi=PendingIntent.getActivity(this,0,open,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
      Notification n=new Notification.Builder(this,"masar_session").setContentTitle("Masar").setContentText("جلسة تركيز جارية. يمكنك إيقافها من التطبيق.").setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setContentIntent(pi).setOngoing(true).build();
      if(Build.VERSION.SDK_INT>=34)startForeground(1,n,ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);else startForeground(1,n);
    }
    private void abandonFocus(){boolean shouldAbandon=focusRequested&&audio!=null&&request!=null;focusRequested=false;focused=false;if(shouldAbandon)audio.abandonAudioFocusRequest(request);}
    private boolean gain(){if(focused)return true;if(audio==null)return false;if(focusRequested)abandonFocus();if(request==null)request=new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).setOnAudioFocusChangeListener(focusListener).build();focused=audio.requestAudioFocus(request)==AudioManager.AUDIOFOCUS_REQUEST_GRANTED;focusRequested=focused;return focused;}
    private int toneFor(int choice){return choice==0?ToneGenerator.TONE_PROP_BEEP2:choice==1?ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD:ToneGenerator.TONE_DTMF_5;}
    private void vibrateIfEnabled(){try{if(!State.prefs(this).getBoolean("haptic",true))return;Vibrator v=(Vibrator)getSystemService(VIBRATOR_SERVICE);if(v==null)return;if(Build.VERSION.SDK_INT>=26)v.vibrate(VibrationEffect.createOneShot(110,VibrationEffect.DEFAULT_AMPLITUDE));else v.vibrate(110);}catch(Exception ignored){}}
    private void play(int kind,int ms){try{if(tone==null||!gain())return;handler.removeCallbacks(finishTone);tone.stopTone();if(tone.startTone(kind,ms))handler.postDelayed(finishTone,Math.max(0,ms)+100L);else abandonFocus();}catch(Exception ignored){stopSound();}}
    private void stopSound(){handler.removeCallbacks(finishTone);if(tone!=null)tone.stopTone();abandonFocus();}
    private final Runnable pulse=new Runnable(){public void run(){
      if(State.status(SessionService.this)!=State.RUNNING){stopSelf();return;}
      long left=State.left(SessionService.this),total=State.prefs(SessionService.this).getLong("total",0),elapsed=Math.max(0,total-left);
      if(left<=0){if(State.completeIfDue(SessionService.this)){stopSound();android.content.SharedPreferences donePrefs=State.prefs(SessionService.this);play(toneFor(donePrefs.getInt("endTone",1)),1200);vibrateIfEnabled();handler.postDelayed(()->stopSelf(),1500);}else stopSelf();return;}
      android.content.SharedPreferences p=State.prefs(SessionService.this);int min=p.getInt("interval",0);long interval=min*60000L,last=p.getLong("lastReminderAt",0L);
      if(min>0&&TimerMath.reminderDue(elapsed,interval,last)){p.edit().putLong("lastReminderAt",elapsed).commit();int choice=p.getInt("sound",0);play(choice==0?ToneGenerator.TONE_PROP_BEEP2:choice==1?ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD:ToneGenerator.TONE_DTMF_5,650);}
      else if(p.getBoolean("tick",false))play(ToneGenerator.TONE_PROP_BEEP,50);
      handler.postDelayed(this,1000);
    }};
    @Override public int onStartCommand(Intent i,int flags,int id){if(i!=null&&ACTION_UPDATE.equals(i.getAction())){stopSound();}if(i!=null&&ACTION_SESSION_START.equals(i.getAction())){android.content.SharedPreferences p=State.prefs(this);play(toneFor(p.getInt("startTone",0)),280);vibrateIfEnabled();}handler.removeCallbacks(pulse);handler.post(pulse);return START_STICKY;}
    @Override public void onDestroy(){handler.removeCallbacksAndMessages(null);stopSound();if(tone!=null)tone.release();super.onDestroy();}
    @Override public IBinder onBind(Intent i){return null;}
}
