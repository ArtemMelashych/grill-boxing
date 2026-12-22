package com.godot.game;

import android.Manifest;
import android.app.Activity;
import android.content.*;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.MediaStore;
import androidx.core.content.FileProvider;
import java.io.*;

/** The fighter card's photos: into the gallery (Pictures/Grill Boxing), or straight to an app. */
public final class PhotoShare {
    private PhotoShare() {}

    private static void copy(InputStream in, OutputStream out) throws IOException {
        byte[] buf = new byte[1 << 16];
        for (int n; (n = in.read(buf)) > 0; ) out.write(buf, 0, n);
    }

    /** "ok", "permission" (asked for it: press again) or "fail". */
    static String save(Activity app, String path) {
        File src = new File(path);
        try {
            ContentResolver resolver = app.getContentResolver();
            ContentValues values = new ContentValues();
            values.put(MediaStore.Images.Media.DISPLAY_NAME, src.getName());
            values.put(MediaStore.Images.Media.MIME_TYPE, "image/png");
            if (Build.VERSION.SDK_INT >= 29) {
                values.put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Grill Boxing");
                values.put(MediaStore.Images.Media.IS_PENDING, 1);
            } else {
                if (app.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                    app.runOnUiThread(() -> app.requestPermissions(new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE}, 7301));
                    return "permission";
                }
                File dir = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Grill Boxing");
                if (!dir.exists() && !dir.mkdirs()) return "fail";
                values.put(MediaStore.Images.Media.DATA, new File(dir, src.getName()).getAbsolutePath());
            }
            Uri uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values);
            if (uri == null) return "fail";
            try (InputStream in = new FileInputStream(src); OutputStream out = resolver.openOutputStream(uri)) {
                if (out == null) return "fail";
                copy(in, out);
            }
            if (Build.VERSION.SDK_INT >= 29) {
                ContentValues done = new ContentValues();
                done.put(MediaStore.Images.Media.IS_PENDING, 0);
                resolver.update(uri, done, null, null);
            }
            return "ok";
        } catch (Exception e) {
            return "fail";
        }
    }

    /** "ok" (opened the app), "chooser" (app not installed: the system share list) or "fail". */
    static String share(Activity app, String path, String packages) {
        try {
            File dir = new File(app.getCacheDir(), "photos");
            if (!dir.exists() && !dir.mkdirs()) return "fail";
            File[] old = dir.listFiles();
            if (old != null) for (File f : old) f.delete();
            File copy = new File(dir, new File(path).getName());
            try (InputStream in = new FileInputStream(path); OutputStream out = new FileOutputStream(copy)) { copy(in, out); }
            Uri uri = FileProvider.getUriForFile(app, app.getPackageName() + ".updates", copy);
            Intent send = new Intent(Intent.ACTION_SEND);
            send.setType("image/png");
            send.putExtra(Intent.EXTRA_STREAM, uri);
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            PackageManager pm = app.getPackageManager();
            for (String pkg : packages.split(",")) {
                Intent direct = new Intent(send).setPackage(pkg);
                if (!pm.queryIntentActivities(direct, 0).isEmpty()) {
                    app.runOnUiThread(() -> app.startActivity(direct));
                    return "ok";
                }
            }
            Intent chooser = Intent.createChooser(send, null);
            app.runOnUiThread(() -> app.startActivity(chooser));
            return "chooser";
        } catch (Exception e) {
            return "fail";
        }
    }
}
