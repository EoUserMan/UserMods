#!/usr/bin/env python3
"""Prepare the pinned FusionCore Android IL2CPP runtime as a library for UserMods.

FusionCore is fetched at an immutable commit and kept under android/fusioncore only
inside the CI workspace. Its upstream GPL-3.0 license is copied into the APK project.
"""
from __future__ import annotations

import re
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UPSTREAM = "https://github.com/All-Of-Us-Mods/FusionCore.git"
UPSTREAM_COMMIT = "37cd79c057a3807d885f9010a7ec1d9a54f2c2fa"
ANDROID = ROOT / "android"
MODULE = ANDROID / "fusioncore"
SOURCE_PREFIX = Path("fusionApp/src/main")


def run(*args: str, cwd: Path | None = None) -> None:
    subprocess.run(args, cwd=cwd, check=True)


def copy_tree(source: Path, destination: Path) -> None:
    if not source.is_dir():
        raise SystemExit(f"Required FusionCore directory missing: {source}")
    shutil.copytree(source, destination, dirs_exist_ok=True)


def patch_once(content: str, old: str, new: str, label: str) -> str:
    if old not in content:
        raise SystemExit(f"Could not patch FusionCore {label}: expected source text not found")
    return content.replace(old, new, 1)


def add_dependency(path: Path, dependency: str) -> None:
    content = path.read_text(encoding="utf-8")
    match = re.search(r"dependencies\s*\{", content)
    if not match:
        content += f"\n\ndependencies {{\n    {dependency}\n}}\n"
    else:
        depth = 1
        index = match.end()
        while index < len(content) and depth:
            if content[index] == "{":
                depth += 1
            elif content[index] == "}":
                depth -= 1
            index += 1
        if depth:
            raise SystemExit(f"Unbalanced dependencies block in {path}")
        block = content[match.end():index - 1]
        if dependency not in block:
            content = content[:index - 1] + f"\n    {dependency}\n" + content[index - 1:]
    path.write_text(content, encoding="utf-8")


def configure_gradle() -> None:
    settings_candidates = [ANDROID / "settings.gradle.kts", ANDROID / "settings.gradle"]
    settings = next((p for p in settings_candidates if p.exists()), None)
    if settings is None:
        raise SystemExit("Flutter Android settings.gradle(.kts) was not generated")
    settings_text = settings.read_text(encoding="utf-8")
    agp = re.search(r'id\("com\.android\.application"\)\s*version\s*"([^"]+)"', settings_text)
    kotlin = re.search(r'id\("org\.jetbrains\.kotlin\.android"\)\s*version\s*"([^"]+)"', settings_text)
    if not agp or not kotlin:
        # Flutter may place plugin versions in the root build file in some templates.
        candidates = [ANDROID / "build.gradle.kts", ANDROID / "build.gradle"]
        root_build = next((p for p in candidates if p.exists()), None)
        root_text = root_build.read_text(encoding="utf-8") if root_build else ""
        agp = agp or re.search(r'com\.android\.application["\s)]*version\s*["\']([^"\']+)', root_text)
        kotlin = kotlin or re.search(r'org\.jetbrains\.kotlin\.android["\s)]*version\s*["\']([^"\']+)', root_text)
    if not agp or not kotlin:
        raise SystemExit("Could not determine Flutter's Android Gradle Plugin and Kotlin plugin versions")

    module_build = f'''plugins {{
    // Reuse plugin versions already resolved by Flutter's root Android build.
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.parcelize")
    id("com.google.protobuf") version "0.10.0"
}}

android {{
    namespace = "dev.allofus.fusioncore"
    compileSdk = 36

    defaultConfig {{
        minSdk = 24
        ndk {{
            abiFilters.add("arm64-v8a")
        }}
    }}

    buildFeatures {{
        prefab = true
        buildConfig = true
    }}

    compileOptions {{
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }}

    ndkVersion = "28.2.13676358"

    externalNativeBuild {{
        cmake {{
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }}
    }}

    packaging {{
        jniLibs {{
            useLegacyPackaging = true
            keepDebugSymbols += listOf("*/arm64-v8a/*.so")
        }}
    }}
}}

kotlin {{
    compilerOptions {{
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }}
}}

protobuf {{
    protoc {{
        artifact = "com.google.protobuf:protoc:4.36.1"
    }}
    generateProtoTasks {{
        all().forEach {{ task ->
            task.builtins {{
                create("java") {{
                    option("lite")
                }}
            }}
        }}
    }}
}}

dependencies {{
    implementation("androidx.core:core:1.16.0")
    implementation("androidx.annotation:annotation:1.9.1")
    implementation("androidx.appcompat:appcompat:1.7.1")
    implementation("androidx.activity:activity:1.10.1")
    implementation("androidx.coordinatorlayout:coordinatorlayout:1.3.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("com.google.protobuf:protobuf-javalite:4.36.1")
}}
'''
    (MODULE / "build.gradle.kts").write_text(module_build, encoding="utf-8")

    # AGP 9 defaults to the new DSL, while this pinned upstream module still
    # uses the stable legacy LibraryExtension DSL. Opt out until migrated.
    gradle_properties = ANDROID / "gradle.properties"
    properties_text = gradle_properties.read_text(encoding="utf-8") if gradle_properties.exists() else ""
    if "android.newDsl=" not in properties_text:
        properties_text += "\nandroid.newDsl=false\n"
    else:
        properties_text = re.sub(r"(?m)^android\.newDsl=.*$", "android.newDsl=false", properties_text)
    gradle_properties.write_text(properties_text, encoding="utf-8")

    include = 'include(":fusioncore")'
    if settings.suffix.lower() == ".kts":
        if include not in settings_text:
            settings_text += "\n\n// UserMods Android IL2CPP runtime\n" + include + "\n"
    else:
        groovy_include = "include ':fusioncore'"
        if groovy_include not in settings_text:
            settings_text += "\n\n// UserMods Android IL2CPP runtime\n" + groovy_include + "\n"
    settings.write_text(settings_text, encoding="utf-8")

    app_build_candidates = [ANDROID / "app/build.gradle.kts", ANDROID / "app/build.gradle"]
    app_build = next((p for p in app_build_candidates if p.exists()), None)
    if app_build is None:
        raise SystemExit("Flutter Android app Gradle file was not generated")
    add_dependency(app_build, 'implementation(project(":fusioncore"))')


def install_module_manifest() -> None:
    manifest = '''<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:extractNativeLibs="true">
        <activity
            android:name="dev.allofus.fusioncore.BootstrapActivity"
            android:process=":game"
            android:launchMode="singleTask"
            android:exported="false"
            android:theme="@style/Theme.Material3.Dark.NoActionBar"
            android:configChanges="mcc|mnc|locale|touchscreen|keyboard|keyboardHidden|navigation|orientation|screenLayout|uiMode|screenSize|smallestScreenSize|fontScale|layoutDirection|density" />
        <activity
            android:name="dev.allofus.fusioncore.StubActivity"
            android:process=":game"
            android:theme="@style/UnityThemeSelector"
            android:configChanges="mcc|mnc|locale|touchscreen|keyboard|keyboardHidden|navigation|orientation|screenLayout|uiMode|screenSize|smallestScreenSize|fontScale|layoutDirection|density"
            android:hardwareAccelerated="true"
            android:launchMode="standard"
            android:exported="false" />
        <activity
            android:name="dev.allofus.fusioncore.SecondaryStubActivity"
            android:process=":game"
            android:theme="@style/UnityThemeSelector"
            android:configChanges="mcc|mnc|locale|touchscreen|keyboard|keyboardHidden|navigation|orientation|screenLayout|uiMode|screenSize|smallestScreenSize|fontScale|layoutDirection|density"
            android:hardwareAccelerated="true"
            android:launchMode="standard"
            android:exported="false" />
    </application>
</manifest>
'''
    (MODULE / "src/main/AndroidManifest.xml").write_text(manifest, encoding="utf-8")


def patch_runtime_sources() -> None:
    runtime_root = MODULE / "src/main/java/dev/allofus/fusioncore"
    game_runtime = runtime_root / "hooks/GameRuntime.java"
    content = game_runtime.read_text(encoding="utf-8")
    content = content.replace(
        "dev.allofus.fusioncore.BuildConfig.APPLICATION_ID",
        "fusionPackageName",
    )
    if "BuildConfig.APPLICATION_ID" in content:
        raise SystemExit("Unexpected BuildConfig.APPLICATION_ID reference remains in GameRuntime")
    content = patch_once(
        content,
        "    private GameRuntime() {}",
        '''    private static volatile String fusionPackageName;

    private GameRuntime() {}

    /** Set the host application package before instrumenting the target game. */
    public static void setFusionPackageName(String packageName) {
        if (packageName == null || packageName.isEmpty()) {
            throw new IllegalArgumentException("FusionCore host package is empty");
        }
        fusionPackageName = packageName;
    }''',
        "host package binding",
    )
    content = patch_once(
        content,
        """                    Context loadingTheme = new ContextThemeWrapper(fusionBase, androidx.appcompat.R.style.Theme_AppCompat);
                    decor.addView(LayoutInflater.from(loadingTheme).inflate(R.layout.loading_view, decor, false));""",
        """                    // UserMods leaves the game's own loading UI unobstructed.
                    // The upstream overlay has no dismissal callback and stays
                    // on top of Among Us after its first activity is created.""",
        "permanent loading overlay removal",
    )
    if "R.layout.loading_view" in content:
        raise SystemExit("FusionCore loading overlay injection was not removed")
    game_runtime.write_text(content, encoding="utf-8")

    # AGP library modules no longer expose BuildConfig.APPLICATION_ID. Bind the
    # real host package from BootstrapActivity before instrumenting the game.
    instrumentation = runtime_root / "hooks/InstrumentationHooks.java"
    content = instrumentation.read_text(encoding="utf-8")
    content = content.replace("import dev.allofus.fusioncore.BuildConfig;\n", "")
    content = patch_once(
        content,
        '    private static final String TAG = "InstrumentationHooks";',
        '''    private static final String TAG = "InstrumentationHooks";
    private static volatile String hostPackageName;

    public static void setHostPackageName(String packageName) {
        if (packageName == null || packageName.isEmpty()) {
            throw new IllegalArgumentException("Host package name is empty");
        }
        hostPackageName = packageName;
    }''',
        "InstrumentationHooks host package binding",
    )
    content = patch_once(
        content,
        "new ComponentName(BuildConfig.APPLICATION_ID, StubActivity.class.getName())",
        "new ComponentName(hostPackageName, StubActivity.class.getName())",
        "InstrumentationHooks host package component",
    )
    instrumentation.write_text(content, encoding="utf-8")

    utilities = runtime_root / "tools/Utilities.java"
    content = utilities.read_text(encoding="utf-8")
    overload = '''
    /** App-scoped runtime data directory; avoids broad external-storage permissions. */
    public static File getExternalFusionCoreDirectory(Context context, @Nullable String targetPackage, @Nullable String Folder) {
        File base = context.getExternalFilesDir("FusionCore");
        File fusionStorage = base != null ? base : new File(context.getFilesDir(), "FusionCore");
        if (targetPackage != null) {
            fusionStorage = new File(fusionStorage, targetPackage);
        }
        if (Folder != null) {
            fusionStorage = new File(fusionStorage, Folder);
        }
        if (!fusionStorage.exists() && !fusionStorage.mkdirs()) {
            Log.e(TAG, "Could not create app-scoped FusionCore directory: " + fusionStorage);
        }
        return fusionStorage;
    }
'''
    marker = "    public static void applyWindowInsets(View root, int basePadding) {"
    content = patch_once(content, marker, overload + "\n" + marker, "app-scoped runtime data directory")
    utilities.write_text(content, encoding="utf-8")

    bootstrap = runtime_root / "BootstrapActivity.java"
    content = bootstrap.read_text(encoding="utf-8")
    content = patch_once(
        content,
        'public static final String EXTRA_TARGET_PACKAGE = "target_package";',
        '''public static final String EXTRA_TARGET_PACKAGE = "target_package";
    public static final String EXTRA_SELECTED_MODS = "usermods_selected_mods";
    public static final String EXTRA_IMPORTED_DLL_PATHS = "usermods_imported_dll_paths";''',
        "UserMods extras",
    )
    content = patch_once(
        content,
        "import dev.allofus.fusioncore.tools.UnityUtils;",
        "import dev.allofus.fusioncore.tools.UnityUtils;\nimport dev.allofus.fusioncore.hooks.InstrumentationHooks;\nimport dev.allofus.fusioncore.tools.UserModsModsManager;\nimport java.util.ArrayList;",
        "UserMods runtime manager import",
    )
    content = patch_once(
        content,
        "    private void runBootstrapFlow(String targetPackage) {",
        "    private void runBootstrapFlow(String targetPackage) {\n        GameRuntime.setFusionPackageName(getPackageName());\n        InstrumentationHooks.setHostPackageName(getPackageName());",
        "host application package before hooks",
    )
    content = patch_once(
        content,
        "File dataOnSdCard = Utilities.getExternalFusionCoreDirectory(targetPackage, null);",
        "File dataOnSdCard = Utilities.getExternalFusionCoreDirectory(appContext, targetPackage, null);",
        "app-scoped runtime storage",
    )
    plugin_install = '''
        // A tiny Android-targeted BepInEx plugin proves that the managed runtime
        // reaches the plugin loader. It only writes a marker to LogOutput.log.
        File defaultPlugins = new File(bepInExDir, "plugins");
        if (!defaultPlugins.isDirectory() && !defaultPlugins.mkdirs()) {
            throw new IllegalStateException("Cannot create BepInEx plugins directory");
        }
        File smokePlugin = new File(defaultPlugins, "UserModsAndroidSmokeTest.dll");
        if (!smokePlugin.isFile()) {
            try (InputStream in = appContext.getAssets().open("UserModsAndroidSmokeTest.dll");
                 FileOutputStream out = new FileOutputStream(smokePlugin, false)) {
                byte[] buffer = new byte[8192];
                int count;
                while ((count = in.read(buffer)) != -1) out.write(buffer, 0, count);
                out.flush();
            } catch (java.io.IOException e) {
                throw new IllegalStateException("Could not install the UserMods runtime smoke-test plugin", e);
            }
        }
        ArrayList<String> selectedMods = getIntent().getStringArrayListExtra(EXTRA_SELECTED_MODS);
        ArrayList<String> importedDllPaths = getIntent().getStringArrayListExtra(EXTRA_IMPORTED_DLL_PATHS);
        UserModsModsManager.install(appContext, bepInExDir, selectedMods, importedDllPaths);

'''
    marker = "        Map<String, String> il2cppMap = useIl2Cpp2Mono"
    content = patch_once(content, marker, plugin_install + marker, "plugin installation before BepInEx initialization")
    bootstrap.write_text(content, encoding="utf-8")

    # Keep the manager's original package and import validation, but support both
    # common path_provider Android directory layouts.
    manager_source = ROOT / "tool/fusioncore/mods/UserModsModsManager.java"
    manager_target = runtime_root / "tools/UserModsModsManager.java"
    manager_content = manager_source.read_text(encoding="utf-8")
    old_root = '''        File allowedRoot = new File(context.getFilesDir(), "app_flutter/eouserloader/imported-mods");
        try {
            allowedRoot = allowedRoot.getCanonicalFile();
        } catch (IOException e) {
            Log.e(TAG, "Could not resolve imported DLL directory", e);
            return installed;
        }
'''
    new_root = '''        Set<String> allowedRoots = new HashSet<>();
        for (File candidate : new File[] {
                new File(context.getFilesDir(), "eouserloader/imported-mods"),
                new File(context.getFilesDir(), "app_flutter/eouserloader/imported-mods")
        }) {
            try {
                allowedRoots.add(candidate.getCanonicalPath());
            } catch (IOException e) {
                Log.w(TAG, "Could not resolve DLL import directory: " + candidate, e);
            }
        }
        if (allowedRoots.isEmpty()) {
            Log.e(TAG, "No valid imported DLL directory could be resolved");
            return installed;
        }
'''
    manager_content = patch_once(manager_content, old_root, new_root, "DLL import path validation")
    old_check = '''                String root = allowedRoot.getPath() + File.separator;
                if (!source.getPath().startsWith(root) || !source.isFile()) {
'''
    new_check = '''                boolean insideImportRoot = false;
                for (String root : allowedRoots) {
                    if (source.getPath().startsWith(root + File.separator)) {
                        insideImportRoot = true;
                        break;
                    }
                }
                if (!insideImportRoot || !source.isFile()) {
'''
    manager_content = patch_once(manager_content, old_check, new_check, "DLL import root check")
    manager_target.write_text(manager_content, encoding="utf-8")


def build_smoke_plugin(source_repo: Path) -> None:
    zip_path = MODULE / "src/main/assets/BepInEx-arm64.zip"
    if not zip_path.is_file():
        raise SystemExit("FusionCore BepInEx runtime asset was not copied")
    with tempfile.TemporaryDirectory(prefix="usermods-bepinex-refs-") as temp_name:
        refs = Path(temp_name)
        found: dict[str, Path] = {}
        with zipfile.ZipFile(zip_path) as archive:
            for entry in archive.infolist():
                name = Path(entry.filename).name
                if name in {"BepInEx.Core.dll", "BepInEx.Unity.IL2CPP.dll"}:
                    destination = refs / name
                    destination.write_bytes(archive.read(entry))
                    found[name] = destination
        missing = {"BepInEx.Core.dll", "BepInEx.Unity.IL2CPP.dll"} - found.keys()
        if missing:
            raise SystemExit("BepInEx runtime ZIP is missing plugin references: " + ", ".join(sorted(missing)))
        project = ROOT / "tool/fusioncore/smoke-test/UserModsAndroidSmokeTest.csproj"
        run(
            "dotnet", "build", str(project), "-c", "Release",
            "-o", str(refs / "output"),
            f"-p:BepInExCoreDir={refs}",
            cwd=ROOT,
        )
        output = refs / "output/UserModsAndroidSmokeTest.dll"
        if not output.is_file():
            raise SystemExit("Android smoke-test plugin build did not produce a DLL")
        destination = MODULE / "src/main/assets/UserModsAndroidSmokeTest.dll"
        shutil.copy2(output, destination)


def main() -> None:
    if not ANDROID.is_dir():
        raise SystemExit("Run this script after flutter create --platforms=android")
    with tempfile.TemporaryDirectory(prefix="usermods-fusioncore-") as temp_name:
        source_repo = Path(temp_name) / "FusionCore"
        run("git", "init", str(source_repo))
        run("git", "remote", "add", "origin", UPSTREAM, cwd=source_repo)
        run("git", "fetch", "--depth", "1", "origin", UPSTREAM_COMMIT, cwd=source_repo)
        run("git", "checkout", "--detach", "FETCH_HEAD", cwd=source_repo)

        source = source_repo / SOURCE_PREFIX
        MODULE.mkdir(parents=True, exist_ok=True)
        target_main = MODULE / "src/main"
        copy_tree(source / "java/dev/allofus/fusioncore", target_main / "java/dev/allofus/fusioncore")
        copy_tree(source / "res", target_main / "res")
        copy_tree(source / "assets", target_main / "assets")
        # The current launcher uses CoreCLR/IL2CPP. The optional il2cpp2mono
        # fallback is not enabled and would add an unnecessary 11 MB to the APK.
        unused_mono_fallback = target_main / "assets/il2cpp2mono-arm64.zip"
        if unused_mono_fallback.exists():
            unused_mono_fallback.unlink()
        copy_tree(source / "jni", target_main / "cpp")
        copy_tree(source / "jniLibs", target_main / "jniLibs")
        proto = source / "proto"
        if proto.is_dir():
            copy_tree(proto, target_main / "proto")

        license_path = source_repo / "LICENSE"
        if not license_path.is_file():
            raise SystemExit("Pinned FusionCore source did not include its GPL-3.0 license")
        shutil.copy2(license_path, MODULE / "FUSIONCORE-LICENSE.txt")
        shutil.copy2(license_path, MODULE / "src/main/assets/FUSIONCORE-LICENSE.txt")

        install_module_manifest()
        patch_runtime_sources()
        configure_gradle()
        build_smoke_plugin(source_repo)

    print(f"Prepared FusionCore {UPSTREAM_COMMIT} as :fusioncore and built UserModsAndroidSmokeTest.dll")


if __name__ == "__main__":
    main()
