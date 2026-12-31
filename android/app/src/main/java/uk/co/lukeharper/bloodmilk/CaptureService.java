package uk.co.lukeharper.bloodmilk;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.media.projection.MediaProjection;
import android.media.projection.MediaProjectionManager;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;

/** Android only lets an app hear other apps while a service with a notification runs. */
public class CaptureService extends Service {
    static volatile MediaProjection projection;

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent intent, int flags, int id) {
        NotificationManager m = getSystemService(NotificationManager.class);
        m.createNotificationChannel(new NotificationChannel("sound", "Listening to other apps", NotificationManager.IMPORTANCE_LOW));
        startForeground(1, new Notification.Builder(this, "sound").setSmallIcon(R.mipmap.ic_launcher).setContentTitle("Bloodmilk is listening to the music").build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION);
        Intent data = intent == null ? null : intent.getParcelableExtra("data");
        if (data == null) { stopSelf(); return START_NOT_STICKY; }
        MediaProjection p = getSystemService(MediaProjectionManager.class).getMediaProjection(android.app.Activity.RESULT_OK, data);
        if (p != null) p.registerCallback(new MediaProjection.Callback() { @Override public void onStop() { projection = null; stopSelf(); } }, new Handler(Looper.getMainLooper()));
        projection = p;
        return START_NOT_STICKY;
    }

    @Override public void onDestroy() { if (projection != null) projection.stop(); projection = null; super.onDestroy(); }
}
