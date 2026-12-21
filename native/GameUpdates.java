package com.godot.game;

import android.app.*;
import android.content.*;
import android.content.pm.*;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.widget.*;
import androidx.core.content.FileProvider;
import java.io.*;
import java.net.*;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.concurrent.*;
import org.json.JSONObject;

/** Only included in the directly distributed APK. Android always confirms installation. */
public final class GameUpdates {
    public static final class Provider extends FileProvider {}
    private static final String RELEASES = "https://github.com/ArtemMelashych/grill-boxing/releases/";
    private static final ExecutorService IO = Executors.newSingleThreadExecutor();
    private final Activity app;
    private File folder;
    private boolean menu, checked, checking, manual, asked, inSettings;
    private volatile boolean cancelled, mandatory;
    private AlertDialog dialog;
    private Release latest;
    private int protocol;

    GameUpdates(Activity activity) {
        app = activity;

    }

    private static final class Release {
        final String version, hash, notes;
        final int code, minimum;
        final long bytes;
        Release(JSONObject obj) throws Exception {
            code = obj.getInt("code");
            minimum = obj.getInt("minProtocol");
            version = obj.getString("version");
            hash = obj.getString("sha256");
            bytes = obj.getLong("size");
            notes = obj.getString("notes");
            if (!version.matches("[0-9]+\\.[0-9]+\\.[0-9]+") || !hash.matches("[0-9a-f]{64}")
                    || bytes <= 0 || bytes > 512L*1024*1024 || notes.length()>800 || minimum<1 || code<1)
                throw new IOException("Invalid release");
        }
    }

    private boolean visible() { return menu && !app.isFinishing() && !app.isDestroyed(); }
    boolean onlineAllowed() { return !mandatory; }

    void menuChanged(boolean open, int format) {
        if (folder == null) {
            folder = new File(app.getCacheDir(), "game-updates");
            IO.execute(() -> {
                new File(folder,"download.part").delete();
                new File(folder,"GrillBoxing.apk").delete();
            });
        }
        menu = open;
        protocol = format;
        if (!open) return;
        if (!checked) check(false);
        else if (latest != null && !asked) offer();
    }

    void resume() {
        if (inSettings && latest != null) {
            inSettings = false;
            if (canInstall()) install(latest);
            else info("Установка не разрешена. Обновление можно повторить через меню.");
        }
    }

    private static HttpURLConnection connect(String address) throws IOException {
        HttpURLConnection conn = (HttpURLConnection)new URL(address).openConnection();
        conn.setConnectTimeout(10000);
        conn.setReadTimeout(25000);
        conn.setUseCaches(false);
        conn.setRequestProperty("Accept-Encoding", "identity");
        conn.setRequestProperty("User-Agent","GrillBoxing-Android");
        if (conn.getResponseCode()!=200 || !"https".equals(conn.getURL().getProtocol())) {
            conn.disconnect();
            throw new IOException("Release unavailable");
        }
        return conn;
    }

    private static Release fetch() throws Exception {
        HttpURLConnection conn = connect(RELEASES+"latest/download/android.json");
        try (InputStream input=conn.getInputStream(); ByteArrayOutputStream data=new ByteArrayOutputStream()) {
            byte[] buf=new byte[2048];
            int n;
            while ((n=input.read(buf))!=-1) {
                if (data.size()+n>16384) throw new IOException();
                data.write(buf,0,n);
            }
            return new Release(new JSONObject(data.toString("UTF-8")));
        } finally { conn.disconnect(); }
    }

    void check(boolean explicit) {
        if (explicit && latest!=null) { offer(); return; }
        manual |= explicit;
        if (checking) return;
        checked = checking = true;
        if (explicit) Toast.makeText(app,"Проверяем обновления…",Toast.LENGTH_SHORT).show();
        IO.execute(() -> {
            try {
                PackageInfo installed=app.getPackageManager().getPackageInfo(app.getPackageName(),0);
                Release release=fetch();
                app.runOnUiThread(() -> {
                    checking=false;
                    boolean show=manual;
                    manual=false;
                    if (release.code>installed.versionCode) {
                        latest=release;
                        mandatory=release.minimum>protocol;
                        offer();
                    } else {
                        if (show) info("Установлена последняя версия "+installed.versionName);
                    }
                });
            } catch (Exception ex) {
                app.runOnUiThread(() -> {
                    checking=false;
                    if (manual) info("Не удалось проверить обновления. Проверь интернет и попробуй ещё раз.");
                    manual=false;
                });
            }
        });
    }

    private void info(String text) {
        if (visible()) new AlertDialog.Builder(app).setTitle("Grill Boxing").setMessage(text)
            .setPositiveButton("ОК", null).show();
    }

    private boolean canInstall() {
        return Build.VERSION.SDK_INT<26 || app.getPackageManager().canRequestPackageInstalls();
    }

    private void offer() {
        if (!visible() || (dialog!=null && dialog.isShowing())) return;
        asked=true;
        Release r=latest;
        String note=mandatory ? "\n\nДля онлайн-боя нужна новая версия. Одиночная игра доступна." : "";
        dialog=new AlertDialog.Builder(app).setTitle("Доступно обновление "+r.version)
            .setMessage(r.notes+note+"\n\nРазмер загрузки — "+((r.bytes+1048575)/1048576)+" МБ")
            .setNegativeButton("Позже",null)
            .setPositiveButton("Обновить",(d,w) -> {
                if (canInstall()) install(r);
                else new AlertDialog.Builder(app).setTitle("Разрешение Android")
                    .setMessage("Разреши установку приложений из Grill Boxing и вернись в игру. Android попросит подтвердить обновление.")
                    .setNegativeButton("Отмена",null)
                    .setPositiveButton("Настройки",(a,b) -> {
                        try {
                            inSettings=true;
                            app.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:"+app.getPackageName())));
                        } catch (ActivityNotFoundException ex) {
                            inSettings=false;
                            info("Установку из этого источника нужно разрешить в настройках телефона.");
                        }
                    }).show();
            }).show();
    }

    private void install(Release r) {
        if (!visible()) return;
        cancelled=false;
        ProgressBar bar=new ProgressBar(app,null,android.R.attr.progressBarStyleHorizontal);
        bar.setMax(100);
        int px=(int)(app.getResources().getDisplayMetrics().density*24);
        bar.setPadding(px,px/2,px,px/2);
        dialog=new AlertDialog.Builder(app).setTitle("Загрузка "+r.version)
            .setView(bar).setMessage("0 %").setNegativeButton("Отмена",(d,w) -> cancelled=true)
            .setOnCancelListener(d -> cancelled=true).show();
        AlertDialog progress=dialog;
        IO.execute(() -> {
            File part=new File(folder,"download.part");
            File apk=new File(folder,"GrillBoxing.apk");
            try {
                if (!folder.isDirectory() && !folder.mkdirs()) throw new IOException();
                if (apk.exists() && !apk.delete()) throw new IOException();
                MessageDigest digest=MessageDigest.getInstance("SHA-256");
                HttpURLConnection conn=connect(RELEASES+"download/android-v"+r.version+"/GrillBoxing-Android.apk");
                try (InputStream input=conn.getInputStream(); OutputStream output=new FileOutputStream(part)) {
                    byte[] buf=new byte[65536];
                    long total=0;
                    int n, last=-1;
                    while ((n=input.read(buf))!=-1) {
                        total+=n;
                        if (total>r.bytes || cancelled || app.isDestroyed()) throw new IOException();
                        output.write(buf,0,n);
                        digest.update(buf,0,n);
                        int percent=(int)(total*100/r.bytes);
                        if (percent!=last) {
                            last=percent;
                            app.runOnUiThread(() -> {
                                bar.setProgress(percent);
                                progress.setMessage(percent==100 ? "Проверка подписи…" : percent+" %");
                            });
                        }
                    }
                    if (total!=r.bytes) throw new IOException();
                } finally { conn.disconnect(); }
                StringBuilder hash=new StringBuilder();
                for (byte value:digest.digest()) hash.append(String.format(java.util.Locale.ROOT,"%02x",value&255));
                if (!r.hash.equals(hash.toString()) || !part.renameTo(apk)) throw new IOException();
                verify(apk,r);
                app.runOnUiThread(() -> {
                    if (!visible() || !progress.isShowing()) return;
                    progress.dismiss();
                    try {
                        Uri uri=FileProvider.getUriForFile(app,app.getPackageName()+".updates",apk);
                        app.startActivity(new Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri,"application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
                    } catch (RuntimeException e) { info("Не удалось открыть установщик Android."); }
                });
            } catch (Exception ex) {
                part.delete();
                apk.delete();
                app.runOnUiThread(() -> {
                    if (!progress.isShowing()) return;
                    progress.dismiss();
                    info("Не удалось загрузить или проверить обновление. Текущая игра сохранена.");
                });
            }
        });
    }

    @SuppressWarnings("deprecation")
    private void verify(File apk, Release release) throws Exception {
        PackageManager pm=app.getPackageManager();
        PackageInfo old=pm.getPackageInfo(app.getPackageName(),PackageManager.GET_SIGNATURES);
        PackageInfo next=pm.getPackageArchiveInfo(apk.getAbsolutePath(),PackageManager.GET_SIGNATURES);
        if (next==null || !old.packageName.equals(next.packageName) || next.versionCode!=release.code
                || next.versionCode<=old.versionCode || !release.version.equals(next.versionName)
                || old.signatures==null || old.signatures.length==0 || !Arrays.equals(old.signatures,next.signatures))
            throw new SecurityException("Invalid update");
    }
}
