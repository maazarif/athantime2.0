#!/usr/bin/env python3
"""Adds what AthanTime needs to the platform folders that `flutter create` makes:
location and notification permissions, the alarm receivers that keep scheduled
alerts alive after a reboot, Java desugaring (needed by flutter_local_notifications),
the app name, and the iOS location message. Safe to run more than once."""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent

def edit(path, fn):
    p = root / path
    if not p.exists():
        print(f"skip {path} (missing)"); return
    s = p.read_text(); n = fn(s)
    if n != s:
        p.write_text(n); print(f"patched {path}")

# ---------------- Android manifest
PERMS = ["INTERNET", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS", "SCHEDULE_EXACT_ALARM",
         "RECEIVE_BOOT_COMPLETED", "VIBRATE"]
RECEIVERS = '''
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
'''
def manifest(s):
    for perm in PERMS:
        tag = f'<uses-permission android:name="android.permission.{perm}"/>'
        if f"android.permission.{perm}\"" not in s:
            s = s.replace("<application", f"{tag}\n    <application", 1)
    if "ScheduledNotificationReceiver" not in s:
        s = s.replace("</application>", RECEIVERS + "    </application>", 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="AthanTime"', s, count=1)
    return s
edit("android/app/src/main/AndroidManifest.xml", manifest)

# ---------------- Android Gradle: core library desugaring
def gradle_kts(s):
    if "isCoreLibraryDesugaringEnabled" not in s:
        s = re.sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", s, count=1)
    if "desugar_jdk_libs" not in s:
        s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    return s
def gradle_groovy(s):
    if "coreLibraryDesugaringEnabled" not in s:
        s = re.sub(r"compileOptions\s*\{", "compileOptions {\n        coreLibraryDesugaringEnabled true", s, count=1)
    if "desugar_jdk_libs" not in s:
        s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    return s
edit("android/app/build.gradle.kts", gradle_kts)
edit("android/app/build.gradle", gradle_groovy)

# ---------------- iOS Info.plist
def plist(s):
    add = ""
    if "NSLocationWhenInUseUsageDescription" not in s:
        add += ("\t<key>NSLocationWhenInUseUsageDescription</key>\n"
                "\t<string>AthanTime uses your location to work out accurate prayer times. It never leaves your phone.</string>\n")
    if add:
        s = s.replace("<dict>", "<dict>\n" + add, 1)
    s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\1AthanTime\2", s, count=1)
    return s
edit("ios/Runner/Info.plist", plist)

# ---------------- iOS AppDelegate: show alerts while the app is open
def app_delegate(s):
    if "UNUserNotificationCenter" in s:
        return s
    s = s.replace("import Flutter", "import Flutter\nimport UserNotifications", 1)
    s = s.replace("GeneratedPluginRegistrant.register(with: self)",
                  "GeneratedPluginRegistrant.register(with: self)\n"
                  "    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate", 1)
    return s
edit("ios/Runner/AppDelegate.swift", app_delegate)

# flutter create adds a counter-app test that doesn't match this app
t = root / "test/widget_test.dart"
if t.exists() and "MyApp" in t.read_text():
    t.unlink(); print("removed template test/widget_test.dart")
