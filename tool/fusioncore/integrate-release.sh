#!/usr/bin/env bash
set -euo pipefail

REPO="EoUserMan/UserMods"
TAG="fusioncore-v1"
ASSET="FusionCore-main.zip"
CACHE_ROOT="tool/fusioncore/.cache"
ZIP="$CACHE_ROOT/$ASSET"
EXTRACTED="$CACHE_ROOT/extracted"
mkdir -p "$CACHE_ROOT"
fail() {
  echo "::error::$*" >&2
  exit 1
}

if [ ! -s "$ZIP" ]; then
  gh release download "$TAG" --repo "$REPO" --pattern "$ASSET" --dir "$CACHE_ROOT" \
    || fail "Could not download $ASSET from release $TAG."
fi
if ! unzip -tq "$ZIP" >/dev/null 2>&1; then
  echo "::warning::Cached FusionCore archive is invalid; downloading it again."
  rm -f "$ZIP"
  gh release download "$TAG" --repo "$REPO" --pattern "$ASSET" --dir "$CACHE_ROOT" --clobber \
    || fail "Could not re-download $ASSET from release $TAG."
  unzip -tq "$ZIP" >/dev/null 2>&1 || fail "Downloaded FusionCore archive is not a valid ZIP."
fi

SOURCE_ROOT="$EXTRACTED/FusionCore-main/fusionApp/src/main"
has_required_release_files() {
  local rel
  for rel in \
    "java/dev/allofus/fusioncore/BootstrapActivity.java" \
    "jni/CMakeLists.txt" \
    "assets/BepInEx-arm64.zip" \
    "jniLibs/arm64-v8a/libdobby.so" \
    "assets/dotnet-arm64.zip" \
    "assets/il2cpp2mono-arm64.zip"; do
    [[ -s "$SOURCE_ROOT/$rel" ]] || return 1
  done
}
if ! has_required_release_files; then
  rm -rf "$EXTRACTED"
  mkdir -p "$EXTRACTED"
  unzip -q "$ZIP" -d "$EXTRACTED" || fail "Could not extract $ASSET."
fi

SRC="$EXTRACTED/FusionCore-main/fusionApp/src/main"
require_file() {
  [[ -s "$1" ]] || fail "Required FusionCore file is missing or empty: $1"
}
require_file "$SRC/java/dev/allofus/fusioncore/BootstrapActivity.java"
require_file "$SRC/jni/CMakeLists.txt"
require_file "$SRC/assets/BepInEx-arm64.zip"
require_file "$SRC/jniLibs/arm64-v8a/libdobby.so"
require_file "$SRC/assets/dotnet-arm64.zip"
require_file "$SRC/assets/il2cpp2mono-arm64.zip"

APP="android/app"
MAIN="$APP/src/main"
mkdir -p "$MAIN/java/dev/allofus/fusioncore" "$MAIN/assets" "$MAIN/jniLibs/arm64-v8a" "$MAIN/proto"

cp -R "$SRC/java/dev/allofus/fusioncore/." "$MAIN/java/dev/allofus/fusioncore/"
cp "tool/fusioncore/mods/UserModsModsManager.java" "$MAIN/java/dev/allofus/fusioncore/tools/UserModsModsManager.java"

# Bridge UserMods' profile and imported-DLL selections into the same Bootstrap
# preparation phase where CriCri installs its packaged plugins.
python3 - "$MAIN/java/dev/allofus/fusioncore/BootstrapActivity.java" <<'PYUSERMODS'
import re
import sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text()
if "UserModsModsManager.install(" not in s:
    # FusionCore releases may format or qualify the Set declaration differently.
    # Match the unique assignment instead of depending on one exact whitespace/type spelling.
    pattern = re.compile(
        r'(?m)^([ \t]*)(?:(?:final\s+)?(?:java\.util\.)?Set<String>\s+(\w+)\s*=\s*)'
        r'ModsManager\.install\s*\([^;]*?\)\s*;'
    )
    matches = list(pattern.finditer(s))
    if len(matches) == 1:
        match = matches[0]
        indent, official_set = match.group(1), match.group(2)
        replacement = match.group(0) + f"""
{indent}java.util.Set<String> userModsPlugins = UserModsModsManager.install(
{indent}        appContext,
{indent}        bepInExDir,
{indent}        getIntent().getStringArrayListExtra("usermods_selected_mods"),
{indent}        getIntent().getStringArrayListExtra("usermods_imported_dlls"));
{indent}{official_set}.addAll(userModsPlugins);"""
        s = s[:match.start()] + replacement + s[match.end():]
    else:
        calls = len(re.findall(r'ModsManager\\.install\\s*\\(', s))
        print(
            "::warning::Optional imported-mod bridge was not injected: "
            f"found {calls} ModsManager.install call(s) and {len(matches)} compatible assignments. "
            "FusionCore bootstrap/game launch integration will continue; imported UserMods DLL loading is skipped."
        )
p.write_text(s)
PYUSERMODS

# UserMods: do not inject FusionCore's floating loading UI over the Among Us activity.
# Keep the native loading callbacks available, but omit the overlay view entirely.
python3 - "$MAIN/java/dev/allofus/fusioncore/hooks/GameRuntime.java" <<'PYNOLOADER'
import sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text()
line = "                    decor.addView(LayoutInflater.from(loadingTheme).inflate(R.layout.loading_view, decor, false));"
if line not in s:
    raise SystemExit("Expected FusionCore loading overlay call was not found")
s = s.replace(line, "                    // UserMods: floating loading overlay disabled.", 1)
p.write_text(s)
PYNOLOADER

# FusionCore Java packages are separate from the app namespace. Import the
# app's generated R class explicitly in every copied Java source that uses R.
python3 - "$MAIN/java/dev/allofus/fusioncore" <<'PY'
import sys
from pathlib import Path
root = Path(sys.argv[1])
for path in root.rglob("*.java"):
    source = path.read_text()
    source = source.replace("import dev.allofus.fusioncore.R;", "import com.eouser.usermods.R;")
    source = source.replace("import dev.allofus.fusioncore.BuildConfig;", "import com.eouser.usermods.BuildConfig;")
    source = source.replace("dev.allofus.fusioncore.BuildConfig", "com.eouser.usermods.BuildConfig")
    if "R." in source and "import com.eouser.usermods.R;" not in source:
        lines = source.splitlines()
        package_index = next((i for i, line in enumerate(lines) if line.startswith("package ")), None)
        if package_index is not None:
            lines.insert(package_index + 1, "")
            lines.insert(package_index + 2, "import com.eouser.usermods.R;")
            source = chr(10).join(lines) + chr(10)
    path.write_text(source)
PY

cp "$SRC/assets/"*.zip "$MAIN/assets/"
# Copy a fallback account bridge. The Android workflow replaces this file with the EriMods-style source build.
# ModsManager verifies this SHA-256 before installing the DLL in BepInEx/plugins.
mkdir -p "$MAIN/assets/mods"
cp "tool/fusioncore/mods/EoUserAccount.dll" "$MAIN/assets/mods/EoUserAccount.dll"
python3 - "$MAIN/assets/mods/mods.json" <<'PYMOD'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
if p.exists():
    try:
        data = json.loads(p.read_text())
    except Exception as e:
        raise SystemExit(f"Cannot parse FusionCore mods catalog: {e}")
else:
    data = {"mods": [], "removidos": []}
mods = data.setdefault("mods", [])
removed = data.setdefault("removidos", [])
mods[:] = [m for m in mods if m.get("file") != "CriCriConta.dll" and m.get("id") != "br.com.cricribr.conta"]
if "CriCriConta.dll" not in removed:
    removed.append("CriCriConta.dll")
mods[:] = [m for m in mods if m.get("id") != "com.eouser.account"]
mods.append({
    "id": "com.eouser.account",
    "name": "EoUser Account",
    "author": "EoUser (base CriCri Mods)",
    "icon": "conta",
    "version": "0.2.1",
    "file": "EoUserAccount.dll",
    "description": "Ponte de autenticação Innersloth no estilo EriMods; substituída pelo build da fonte na CI.",
    "hidden": True,
    "listed": True,
    "enabledByDefault": True,
    "gameVersions": [],
    "sha256": "8e922e77e18f7f848c25d25079597e3723eeb9306a86ccb81af915deffdb2718"
})
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + chr(10))
PYMOD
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

# Provide default-locale fallbacks for FusionCore strings that exist only in
# translated resource folders. Android lint treats orphan translations as fatal.
python3 - "$MAIN/res/values/strings.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
from pathlib import Path
p = Path(sys.argv[1])
p.parent.mkdir(parents=True, exist_ok=True)
if p.exists():
    tree = ET.parse(p); root = tree.getroot()
else:
    root = ET.Element("resources"); tree = ET.ElementTree(root)
known = {e.attrib.get("name") for e in root if e.tag == "string"}
fallbacks = {
    "bootstrap_mono_file_picker_error": "Unable to open the managed DLL ZIP file picker.",
    "bootstrap_mono_missing_dlls": "No managed DLL ZIP file was provided for Il2Cpp2Mono.",
}
for name, value in fallbacks.items():
    if name not in known:
        ET.SubElement(root, "string", {"name": name}).text = value
tree.write(p, encoding="utf-8", xml_declaration=True)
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

# EriMods-style return: let Android offer UserMods in the system share sheet
# for plain-text links copied/shared from the official Innersloth account page.
python3 - "$MAIN/AndroidManifest.xml" <<'PYSHARE'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text()
pattern = re.compile(r'<activity\b(?=[^>]*android:name="(?:\.MainActivity|com\.eouser\.usermods\.MainActivity)")[^>]*>.*?</activity>', re.S)
match = pattern.search(s)
if not match:
    raise SystemExit("Could not find UserMods MainActivity in AndroidManifest.xml to add the share intent filter")
block = match.group(0)
if "android.intent.action.SEND" not in block:
    intent_filter = """
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
"""
    block = block.replace("</activity>", intent_filter + "        </activity>")
    s = s[:match.start()] + block + s[match.end():]
    p.write_text(s)
PYSHARE

# Add the FusionCore Android/NDK build configuration to the generated Flutter app.
python3 - "$APP/build.gradle.kts" <<'PY'
import sys
from pathlib import Path

p = Path(sys.argv[1])
s = p.read_text()

if 'com.google.protobuf' not in s:
    s = s.replace('plugins {', 'plugins {\n    id("com.google.protobuf") version "0.9.4"', 1)

if 'kotlin-parcelize' not in s:
    lines = s.splitlines(keepends=True)
    # Apply parcelize after the Android application plugin. Recent Flutter
    # templates may use a version-catalog alias for Kotlin, not a literal ID.
    plugin_index = next(
        (i for i, line in enumerate(lines)
         if 'id("com.android.application")' in line
         or "id('com.android.application')" in line
         or "alias(libs.plugins.android.application)" in line),
        None,
    )
    if plugin_index is None:
        raise SystemExit("Could not find Android application plugin in generated Gradle file")
    newline = "\n" if lines[plugin_index].endswith("\n") else ""
    lines.insert(plugin_index + 1, '    id("kotlin-parcelize")' + newline)
    s = "".join(lines)

# Add each Android dependency independently. Do not gate Material or
# AppCompat on whether a different dependency happens to be present.
dependency_lines = [
    '    implementation("androidx.core:core:1.15.0")',
    '    implementation("androidx.annotation:annotation:1.9.1")',
    '    implementation("androidx.appcompat:appcompat:1.7.0")',
    '    implementation("androidx.coordinatorlayout:coordinatorlayout:1.2.0")',
    '    implementation("com.google.android.material:material:1.12.0")',
    '    implementation("com.google.protobuf:protobuf-javalite:4.35.1")',
]
nl = chr(10)
if 'dependencies {' not in s:
    s += nl + 'dependencies {' + nl + nl.join(dependency_lines) + nl + '}' + nl
else:
    for dependency in dependency_lines:
        coordinate = dependency.split('"')[1]
        if coordinate not in s:
            s = s.replace('dependencies {', 'dependencies {' + nl + dependency, 1)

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

# Force the generated Flutter app to build only the ABI shipped by
# FusionCore. Clear any ABI filters supplied by Flutter before adding ARM64;
# using += alone can leave armeabi-v7a enabled and trigger a missing libdobby.so.
arm64_block = '''        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }'''
s = s.replace('        ndk { abiFilters += listOf("arm64-v8a") }', arm64_block)
if 'abiFilters.clear()' not in s:
    marker = 'defaultConfig {'
    if marker not in s:
        raise SystemExit("Could not find defaultConfig to restrict Android ABIs")
    s = s.replace(marker, marker + nl + arm64_block, 1)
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
