package com.godot.game;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import java.util.concurrent.TimeUnit;

public final class BeltReminder extends BroadcastReceiver {
    static final int REQUEST = 32178;
    private static final String CHANNEL = "belt_defense";
    private static final int FLAGS = PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT;
    private static final long DELAY = TimeUnit.DAYS.toMillis(3);

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE);
    }

    private static boolean allowed(Context c) {
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        if (!nm.areNotificationsEnabled()) return false;
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel channel = nm.getNotificationChannel(CHANNEL);
            if (channel != null && channel.getImportance() == NotificationManager.IMPORTANCE_NONE) return false;
        }
        return true;
    }

    static String status(Context c) {
        if (!prefs(c).getBoolean("enabled", false)) return "off";
        return allowed(c) ? "on" : "blocked";
    }

    static void toggle(Activity a) {
        if ("on".equals(status(a))) {
            prefs(a).edit().putBoolean("enabled", false).apply();
            returned(a);
            return;
        }
        if (Build.VERSION.SDK_INT >= 26) {
            a.getSystemService(NotificationManager.class).createNotificationChannel(
                new NotificationChannel(CHANNEL, GameUpdates.t("Защита пояса","Belt defence"), NotificationManager.IMPORTANCE_DEFAULT));
        }
        boolean asked = prefs(a).getBoolean("asked", false);
        prefs(a).edit().putBoolean("enabled", true).apply();
        if (allowed(a)) return;
        if (Build.VERSION.SDK_INT >= 33 && (!asked || a.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))) {
            prefs(a).edit().putBoolean("asked", true).apply();
            a.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQUEST);
        } else {
            a.startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", a.getPackageName(), null)));
        }
    }

    private static PendingIntent alarm(Context c) {
        return PendingIntent.getBroadcast(c, REQUEST, new Intent(c, BeltReminder.class), FLAGS);
    }

    static void returned(Context c) {
        prefs(c).edit().remove("due").apply();
        c.getSystemService(AlarmManager.class).cancel(alarm(c));
        c.getSystemService(NotificationManager.class).cancel(REQUEST);
    }

    static void left(Context c) {
        if (!"on".equals(status(c))) return;
        long due = System.currentTimeMillis() + DELAY;
        prefs(c).edit().putLong("due", due).apply();
        schedule(c, due);
    }

    private static void schedule(Context c, long due) {
        // A reminder may wait for a battery-friendly wakeup. No exact alarm permission.
        c.getSystemService(AlarmManager.class).set(AlarmManager.RTC_WAKEUP, due, alarm(c));
    }

    @Override public void onReceive(Context c, Intent intent) {
        long due = prefs(c).getLong("due", 0);
        if (due == 0 || !"on".equals(status(c))) return;
        if (System.currentTimeMillis() < due) {
            schedule(c, due);
            return;
        }
        prefs(c).edit().remove("due").apply();
        Intent open = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if (open == null) return;
        Notification.Builder builder = Build.VERSION.SDK_INT >= 26
            ? new Notification.Builder(c, CHANNEL) : new Notification.Builder(c);
        String msg = GameUpdates.t("Эй, чемпион! Ты давно не защищал свой пояс. Пора на ринг!","Hey, champ! You haven't defended your belt in a while. Time to get in the ring!");
        Notification notification = builder.setSmallIcon(R.drawable.belt_notification)
            .setContentTitle("Grill Boxing").setContentText(msg)
            .setStyle(new Notification.BigTextStyle().bigText(msg))
            .setAutoCancel(true).setContentIntent(PendingIntent.getActivity(c, REQUEST, open, FLAGS)).build();
        try {
            c.getSystemService(NotificationManager.class).notify(REQUEST, notification);
        } catch (SecurityException ignored) {
            // Access was revoked between the permission check and delivery.
        }
    }
}
