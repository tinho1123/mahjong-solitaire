package com.jadelantern.notify;

import android.Manifest;
import android.app.Activity;
import android.app.AlarmManager;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;

import androidx.annotation.NonNull;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/** Lembrete diário do Jade Lantern: agenda uma notificação local. */
public class JadeNotify extends GodotPlugin {

    public JadeNotify(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "JadeNotify";
    }

    @UsedByGodot
    public boolean hasPermission() {
        Activity a = getActivity();
        if (a == null) return false;
        if (Build.VERSION.SDK_INT < 33) return true;
        return a.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED;
    }

    @UsedByGodot
    public void requestPermission() {
        Activity a = getActivity();
        if (a != null && Build.VERSION.SDK_INT >= 33 && !hasPermission()) {
            a.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7101);
        }
    }

    private PendingIntent pending(Context ctx, int id, String title, String body, int flags) {
        Intent i = new Intent(ctx, NotifyReceiver.class);
        i.putExtra(NotifyReceiver.EXTRA_ID, id);
        i.putExtra(NotifyReceiver.EXTRA_TITLE, title);
        i.putExtra(NotifyReceiver.EXTRA_BODY, body);
        return PendingIntent.getBroadcast(ctx, id, i, flags | PendingIntent.FLAG_IMMUTABLE);
    }

    @UsedByGodot
    public void schedule(int id, String title, String body, int delaySeconds) {
        Activity a = getActivity();
        if (a == null) return;
        Context ctx = a.getApplicationContext();
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        PendingIntent pi = pending(ctx, id, title, body, PendingIntent.FLAG_UPDATE_CURRENT);
        long when = System.currentTimeMillis() + Math.max(60, delaySeconds) * 1000L;
        // Alarme não exato: não precisa de permissão especial e economiza bateria.
        am.set(AlarmManager.RTC_WAKEUP, when, pi);
    }

    @UsedByGodot
    public void cancel(int id) {
        Activity a = getActivity();
        if (a == null) return;
        Context ctx = a.getApplicationContext();
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        PendingIntent pi = pending(ctx, id, "", "", PendingIntent.FLAG_NO_CREATE);
        if (am != null && pi != null) {
            am.cancel(pi);
            pi.cancel();
        }
        NotificationManager nm = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm != null) nm.cancel(id);
    }
}
