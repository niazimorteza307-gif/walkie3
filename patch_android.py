#!/usr/bin/env python3
"""Patch the Flutter-generated android/ folder for the Walkie app.

Run from the `app` directory AFTER `flutter create .`:
    python3 ../tools/patch_android.py
Sets minSdk 26 and adds the permissions the app needs.
"""
import pathlib
import re
import sys

PERMS = [
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>',
    '<uses-permission android:name="android.permission.CHANGE_WIFI_STATE"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>',
    '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>',
    '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH_SCAN"/>',
    '<uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES" android:usesPermissionFlags="neverForLocation"/>',
    '<uses-permission android:name="android.permission.RECORD_AUDIO"/>',
]

root = pathlib.Path("android")
manifest = root / "app/src/main/AndroidManifest.xml"
if not manifest.exists():
    sys.exit("android/ not found - run `flutter create .` first")

# --- manifest ---
text = manifest.read_text(encoding="utf-8")
if "BLUETOOTH_SCAN" not in text:
    block = "\n    ".join(PERMS) + "\n    "
    text = text.replace("<application", block + "<application", 1)
    manifest.write_text(text, encoding="utf-8")
    print("manifest: permissions added")
else:
    print("manifest: already patched")

# --- minSdk 26 (Groovy or Kotlin DSL) ---
done = False
for name in ("build.gradle.kts", "build.gradle"):
    f = root / "app" / name
    if not f.exists():
        continue
    s = f.read_text(encoding="utf-8")
    new = re.sub(r"minSdk(Version)?\s*=?\s*flutter\.minSdkVersion", "minSdk = 26", s)
    new = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 26", new)
    if new != s:
        f.write_text(new, encoding="utf-8")
        print(f"{name}: minSdk set to 26")
        done = True
if not done:
    print("WARNING: could not find minSdk line; set minSdk to 26 manually")
