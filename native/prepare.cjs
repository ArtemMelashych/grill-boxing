// Patch only generated Godot templates. Re-running refreshes the native code.
const fs = require("node:fs");
const path = require("node:path");
const [platform, root] = process.argv.slice(2);
const file = name => path.join(root, name);
function inject(name, marker, after, guard) {
  const p = file(name);
  const src = fs.readFileSync(p, "utf8");
  if (src.includes(guard)) return;
  if (!src.includes(marker)) throw Error("Unexpected Godot template in " + name);
  fs.writeFileSync(p, src.replace(marker, marker + after));
}

if (platform === "android") {
  const main = "dataLib/src/main/";
  const java = main + "java/com/godot/game/";
  fs.copyFileSync(path.join(__dirname,"GameUpdates.java"),file(java+"GameUpdates.java"));
  inject(java+"GodotApp.java","public class GodotApp extends GodotActivity {",`
    private final GameUpdates updates = new GameUpdates(this);
    public void updatesMenu(boolean open, int protocol) { runOnUiThread(() -> updates.menuChanged(open, protocol)); }
    public void checkGameUpdates() { runOnUiThread(() -> updates.check(true)); }
    public boolean onlineAllowed() { return updates.onlineAllowed(); }
`,"public void updatesMenu(");
  inject(java+"GodotApp.java","super.onResume();","\n        updates.resume();","updates.resume();");
  inject(main+"AndroidManifest.xml","<application>",`
        <provider android:name="com.godot.game.GameUpdates$Provider"
            android:authorities="\${applicationId}.updates" android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/game_update_paths" />
        </provider>`, "GameUpdates$Provider");
  fs.mkdirSync(file(main+"res/xml"),{recursive:true});
  fs.writeFileSync(file(main+"res/xml/game_update_paths.xml"),'<paths><cache-path name="updates" path="game-updates/" /><cache-path name="photos" path="photos/" /></paths>');
  // Fighter card photos: gallery and share to TikTok / Instagram (the apps must be visible to us).
  fs.copyFileSync(path.join(__dirname,"PhotoShare.java"),file(java+"PhotoShare.java"));
  inject(java+"GodotApp.java","public class GodotApp extends GodotActivity {",`
    public String savePhoto(String path) { return PhotoShare.save(this, path); }
    public String sharePhoto(String path, String packages) { return PhotoShare.share(this, path, packages); }
`,"public String savePhoto(");
  {
    const p=file(main+"AndroidManifest.xml");
    const src=fs.readFileSync(p,"utf8");
    if (!src.includes("com.instagram.android")) {
      if (!src.includes("<application")) throw Error("Unexpected Godot template in AndroidManifest.xml");
      fs.writeFileSync(p,src.replace("<application",`<queries>
        <package android:name="com.zhiliaoapp.musically" />
        <package android:name="com.ss.android.ugc.trill" />
        <package android:name="com.instagram.android" />
    </queries>
    <application`));
    }
  }
  fs.copyFileSync(path.join(__dirname, "BeltReminder.java"), file(java + "BeltReminder.java"));
  inject(java + "GodotApp.java", "public class GodotApp extends GodotActivity {", `
    public String beltStatus() { return BeltReminder.status(this); }
    public void toggleBelt() { runOnUiThread(() -> BeltReminder.toggle(this)); }
    @Override public void onStop() {
        super.onStop();
        if (!isChangingConfigurations()) BeltReminder.left(this);
    }
`, "public String beltStatus()");
  inject(java + "GodotApp.java", "super.onResume();", "\n        BeltReminder.returned(this);", "BeltReminder.returned(this)");
  inject(main + "AndroidManifest.xml", "<application>", `
        <receiver android:name="com.godot.game.BeltReminder" android:exported="false">
            <intent-filter><action android:name="android.intent.action.BOOT_COMPLETED" /></intent-filter>
        </receiver>`, "com.godot.game.BeltReminder");
  fs.mkdirSync(file(main + "res/drawable"), {recursive:true});
  fs.writeFileSync(file(main + "res/drawable/belt_notification.xml"), `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M6,2H18V4H22V7Q22,12 16,13Q15,15 13,15V19H17V22H7V19H11V15Q9,15 8,13Q2,12 2,7V4H6Z M6,6H4V7Q4,10 7,11L6,6 M18,6L17,11Q20,10 20,7V6Z" android:fillType="evenOdd"/>
</vector>`);
  const rules=file("proguard-rules.pro");
  if (!fs.existsSync(rules) || !fs.readFileSync(rules,"utf8").includes("beltStatus"))
    fs.appendFileSync(rules,"\n-keep class com.godot.game.GodotApp { public java.lang.String beltStatus(); public void toggleBelt(); }\n");
  if (!fs.readFileSync(rules,"utf8").includes("savePhoto"))
    fs.appendFileSync(rules,"\n-keep class com.godot.game.GodotApp { public java.lang.String savePhoto(java.lang.String); public java.lang.String sharePhoto(java.lang.String,java.lang.String); }\n");
  if (!fs.readFileSync(rules,"utf8").includes("updatesMenu"))
    fs.appendFileSync(rules,"\n-keep class com.godot.game.GodotApp { public void updatesMenu(boolean,int); public void checkGameUpdates(); public boolean onlineAllowed(); }\n");
  inject("gradle.properties","org.gradle.jvmargs=-Xmx4536m"," -Dfile.encoding=UTF-8","-Dfile.encoding=UTF-8");
} else if (platform === "ios") {
  fs.copyFileSync(path.join(__dirname,"BeltReminder.swift"),file("GrillBoxing/dummy.swift"));
  inject("GrillBoxing/dummy.cpp","// Godot Plugins",'\nextern "C" void grill_install_reminder();','extern "C" void grill_install_reminder();');
  inject("GrillBoxing/dummy.cpp","void godot_apple_embedded_plugins_initialize() {","\n    grill_install_reminder();","    grill_install_reminder();");
  const pbx=file("GrillBoxing.xcodeproj/project.pbxproj");
  fs.writeFileSync(pbx,fs.readFileSync(pbx,"utf8").replaceAll("DEVELOPMENT_TEAM = 0000000000;",'DEVELOPMENT_TEAM = "";'));
} else throw Error("Expected android or ios and the exported template directory");
