#!/usr/bin/env bash
set -euo pipefail

REPO="EoUserMan/UserMods"
TAG="fusioncore-v1"
ASSET="FusionCore-main.zip"
CACHE_ROOT="tool/fusioncore/.cache"
ZIP="$CACHE_ROOT/$ASSET"
EXTRACTED="$CACHE_ROOT/extracted"
mkdir -p "$CACHE_ROOT"
if [ ! -s "$ZIP" ]; then
  gh release download "$TAG" --repo "$REPO" --pattern "$ASSET" --dir "$CACHE_ROOT"
fi
if [ ! -f "$EXTRACTED/FusionCore-main/fusionApp/src/main/java/dev/allofus/fusioncore/BootstrapActivity.java" ]; then
  rm -rf "$EXTRACTED"
  mkdir -p "$EXTRACTED"
  unzip -q "$ZIP" -d "$EXTRACTED"
fi
SRC="$EXTRACTED/FusionCore-main/fusionApp/src/main"
test -f "$SRC/java/dev/allofus/fusioncore/BootstrapActivity.java"
test -f "$SRC/jni/CMakeLists.txt"
test -f "$SRC/assets/BepInEx-arm64.zip"
test -f "$SRC/jniLibs/arm64-v8a/libdobby.so"
test -f "$SRC/assets/dotnet-arm64.zip"
test -f "$SRC/assets/il2cpp2mono-arm64.zip"

APP="android/app"
MAIN="$APP/src/main"
mkdir -p "$MAIN/java/dev/allofus/fusioncore" "$MAIN/assets" "$MAIN/jniLibs/arm64-v8a" "$MAIN/proto"

cp -R "$SRC/java/dev/allofus/fusioncore/." "$MAIN/java/dev/allofus/fusioncore/"
cp "$SRC/assets/"*.zip "$MAIN/assets/"
cp "$SRC/jniLibs/arm64-v8a/"*.so "$MAIN/jniLibs/arm64-v8a/"
cp "$SRC/proto/"*.proto "$MAIN/proto/"

# Keep FusionCore's native build isolated from Flutter's generated native code.
rm -rf "$APP/src/main/fusioncore-jni"
cp -R "$SRC/jni" "$APP/src/main/fusioncore-jni"

# Merge Android resources without replacing UserMods resources with FusionCore branding.
python3 - "$SRC/res" "$MAIN/res" <<'PY'
import sys, shutil, xml.etree.ElementTree as ET
from pathlib import Path
source, target = map(Path, sys.argv[1:])
target.mkdir(parents=True, exist_ok=True)
for folder in source.iterdir():
    dest = target / folder.name
    if not folder.is_dir():
        continue
    dest.mkdir(parents=True, exist_ok=True)
    if folder.name.startswith("values"):
        for xml in folder.glob("*.xml"):
            out = dest / xml.name
            try:
                src_root = ET.parse(xml).getroot()
                if out.exists():
                    dst_tree = ET.parse(out); dst_root = dst_tree.getroot()
                    existing = {(e.tag, e.attrib.get("name")) for e in dst_root}
                    for element in src_root:
                        key = (element.tag, element.attrib.get("name"))
                        if key not in existing:
                            dst_root.append(element)
                    dst_tree.write(out, encoding="utf-8", xml_declaration=True)
                else:
                    shutil.copy2(xml, out)
            except ET.ParseError:
                if not out.exists(): shutil.copy2(xml, out)
    else:
        for item in folder.rglob("*"):
            if item.is_file():
                rel = item.relative_to(folder)
                dest_file = dest / rel
                dest_file.parent.mkdir(parents=True, exist_ok=True)
                if not dest_file.exists():
                    shutil.copy2(item, dest_file)
PY

# Merge only the FusionCore activities; UserMods remains the launcher application.
python3 - "$MAIN/AndroidManifest.xml" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1]); s=p.read_text()
activities = [
'''<activity android:name="dev.allofus.fusioncore.BootstrapActivity" android:theme="@style/Theme.Material3.Dark.NoActionBar" android:screenOrientation="locked" android:configChanges="mcc|mnc|locale|touchscreen|keyboard|keyboardHidden|navigation|orientation|screenLayout|uiMode|screenSize|smallestScreenSize|fontScale|layoutDirection|density" android:launchMode="singleTask" android:exported="false" />''',
'''<activity android:name="dev.allofus.fusioncore.GameSettingsActivity" android:theme="@style/Theme.Material3.Dark.NoActionBar" android:exported="false" />''',
'''<activity android:name="dev.allofus.fusioncore.SecondaryStubActivity" android:theme="@style/UnityThemeSelector" android:hardwareAccelerated="true" android:launchMode="standard" android:exported="false" />''',
'''<activity android:name="dev.allofus.fusioncore.StubActivity" android:theme="@style/UnityThemeSelector" android:hardwareAccelerated="true" android:launchMode="singleTask" android:exported="false" />'''
]
for a in activities:
    name=a.split('android:name="')[1].split('"')[0]
    if name not in s: s=s.replace('</application>', '        '+a+'\n    </application>')
p.write_text(s)
PY

# Add the FusionCore Android/NDK build configuration to the generated Flutter app.
python3 - "$APP/build.gradle.kts" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1]); s=p.read_text()
if 'com.google.protobuf' not in s:
    s=s.replace('plugins {', 'plugins {\n    id("com.google.protobuf") version "0.9.4"', 1)
if 'kotlin-parcelize' not in s:
    # Flutter templates use either the legacy kotlin-android ID or the
    # fully-qualified Kotlin Android plugin ID, depending on Flutter version.
    import re
    marker = re.search(r'^\\s*id\\(["\\'](?:kotlin-android|org\\.jetbrains\\.kotlin\\.android)["\\']\\).*
if 'androidx.appcompat:appcompat' not in s:
    s=s.replace('dependencies {', '''dependencies {
    implementation("androidx.core:core:1.19.0")
    implementation("androidx.annotation:annotation:1.10.0")
    implementation("androidx.appcompat:appcompat:1.8.0")
    implementation("androidx.coordinatorlayout:coordinatorlayout:1.3.0")
    implementation("com.google.android.material:material:1.14.0")
    implementation("com.google.protobuf:protobuf-javalite:4.36.1")''', 1)
if 'path = file("src/main/fusioncore-jni/CMakeLists.txt")' not in s:
    s=s.replace('android {', '''android {
    buildFeatures { prefab = true; buildConfig = true }
    ndkVersion = "27.2.12479018"
    defaultConfig {
        ndk { abiFilters += listOf("arm64-v8a") }
        externalNativeBuild {
            cmake { cppFlags += listOf("-std=c++20") }
        }
    }
    externalNativeBuild {
        cmake {
            path = file("src/main/fusioncore-jni/CMakeLists.txt")
            version = "3.22.1"
        }
    }''', 1)
if 'protobuf {' not in s:
    s += '''
\nprotobuf {
    protoc { artifact = "com.google.protobuf:protoc:4.35.1" }
    generateProtoTasks {
        all().forEach { task ->
            task.builtins { create("java") { option("lite") } }
        }
    }
}
'''
p.write_text(s)
PY

echo "FusionCore source, ARM64 runtimes, native code and Android metadata staged."
, s, re.M)
    if not marker:
        raise SystemExit("Could not find Kotlin Android plugin (kotlin-android or org.jetbrains.kotlin.android)")
    line = marker.group(0)
    s=s[:marker.end()] + '\n    id("kotlin-parcelize")' + s[marker.end():]
if 'androidx.appcompat:appcompat' not in s:
    s=s.replace('dependencies {', '''dependencies {
    implementation("androidx.core:core:1.19.0")
    implementation("androidx.annotation:annotation:1.10.0")
    implementation("androidx.appcompat:appcompat:1.8.0")
    implementation("androidx.coordinatorlayout:coordinatorlayout:1.3.0")
    implementation("com.google.android.material:material:1.14.0")
    implementation("com.google.protobuf:protobuf-javalite:4.36.1")''', 1)
if 'path = file("src/main/fusioncore-jni/CMakeLists.txt")' not in s:
    s=s.replace('android {', '''android {
    buildFeatures { prefab = true; buildConfig = true }
    ndkVersion = "27.2.12479018"
    defaultConfig {
        ndk { abiFilters += listOf("arm64-v8a") }
        externalNativeBuild {
            cmake { cppFlags += listOf("-std=c++20") }
        }
    }
    externalNativeBuild {
        cmake {
            path = file("src/main/fusioncore-jni/CMakeLists.txt")
            version = "3.22.1"
        }
    }''', 1)
if 'protobuf {' not in s:
    s += '''
\nprotobuf {
    protoc { artifact = "com.google.protobuf:protoc:4.35.1" }
    generateProtoTasks {
        all().forEach { task ->
            task.builtins { create("java") { option("lite") } }
        }
    }
}
'''
p.write_text(s)
PY

echo "FusionCore source, ARM64 runtimes, native code and Android metadata staged."
