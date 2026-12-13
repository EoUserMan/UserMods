#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ASSET_DIR="$ROOT/android/app/src/main/assets"
SOURCE="$ROOT/tool/fusioncore/mods/source/Plugin.cs"
ZIP="$ASSET_DIR/BepInEx-arm64.zip"
WORK="$ROOT/tool/fusioncore/.cache/account-plugin-build"
OUT="$WORK/out"

[[ -s "$ZIP" ]] || { echo "::error::BepInEx-arm64.zip não encontrado em $ASSET_DIR"; exit 1; }
[[ -s "$SOURCE" ]] || { echo "::error::Fonte do plugin não encontrada: $SOURCE"; exit 1; }

rm -rf "$WORK"
mkdir -p "$WORK/extracted" "$OUT"
unzip -q "$ZIP" -d "$WORK/extracted"

find_one() {
  local name="$1"
  find "$WORK/extracted" -type f -name "$name" -print -quit
}

CORE="$(find_one BepInEx.Core.dll)"
IL2CPP="$(find_one BepInEx.Unity.IL2CPP.dll)"
HARMONY="$(find_one 0Harmony.dll)"
[[ -n "$HARMONY" ]] || HARMONY="$(find_one HarmonyX.dll)"
[[ -n "$CORE" && -n "$IL2CPP" && -n "$HARMONY" ]] || {
  echo "::error::Não encontrei BepInEx.Core, BepInEx.Unity.IL2CPP e Harmony no pacote ARM64."
  exit 1
}

python3 - "$WORK" "$SOURCE" "$CORE" "$IL2CPP" "$HARMONY" <<'PY'
import sys
from pathlib import Path
work, source, core, il2cpp, harmony = map(Path, sys.argv[1:])
references = [core, il2cpp, harmony]
root = core.parent
for name in (
    "Il2CppInterop.Runtime.dll",
    "Il2CppInterop.Common.dll",
    "Il2CppInterop.HarmonySupport.dll",
    "BepInEx.Preloader.Core.dll",
    "UnityEngine.CoreModule.dll",
    "UnityEngine.IMGUIModule.dll",
    "Il2CppInterop.Runtime.dll",
    "Il2Cppmscorlib.dll",
):
    candidates = list((work / "extracted").rglob(name))
    if candidates:
        references.append(candidates[0])
seen = set()
items = []
for index, path in enumerate(references):
    key = path.name.lower()
    if key in seen:
        continue
    seen.add(key)
    items.append(
        f'<Reference Include="ref{index}"><HintPath>{path}</HintPath><Private>false</Private></Reference>'
    )
project = f"""<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <OutputType>Library</OutputType>
    <AssemblyName>EoUserAccount</AssemblyName>
    <RootNamespace>EoUserMods.Account</RootNamespace>
    <ImplicitUsings>enable</ImplicitUsings>
    <Nullable>enable</Nullable>
    <LangVersion>latest</LangVersion>
    <GenerateAssemblyInfo>false</GenerateAssemblyInfo>
    <EnableDefaultCompileItems>false</EnableDefaultCompileItems>
    <NoWarn>$(NoWarn);CS0618;CS8600;CS8602;CS8604</NoWarn>
  </PropertyGroup>
  <ItemGroup>
    <Compile Include="{source}" />
  </ItemGroup>
  <ItemGroup>
    {''.join(items)}
  </ItemGroup>
</Project>
"""
(work / "EoUserAccount.csproj").write_text(project, encoding="utf-8")
PY

dotnet build "$WORK/EoUserAccount.csproj" --configuration Release --output "$OUT" --nologo

DEST="$ASSET_DIR/mods/EoUserAccount.dll"
[[ -s "$OUT/EoUserAccount.dll" ]] || { echo "::error::Build não gerou EoUserAccount.dll"; exit 1; }
mkdir -p "$(dirname "$DEST")"
cp "$OUT/EoUserAccount.dll" "$DEST"

python3 - "$ASSET_DIR/mods/mods.json" "$DEST" <<'PY'
import hashlib, json, sys
from pathlib import Path
catalog = Path(sys.argv[1])
dll = Path(sys.argv[2])
data = json.loads(catalog.read_text(encoding="utf-8"))
digest = hashlib.sha256(dll.read_bytes()).hexdigest()
for mod in data.get("mods", []):
    if mod.get("file") == dll.name or mod.get("id") == "com.eouser.account":
        mod["sha256"] = digest
        mod["version"] = "1.0.0"
        mod["name"] = "UserMods Innersloth Login"
        mod["author"] = "EoUser"
        mod["description"] = "Ponte de autenticação Innersloth no estilo EriMods para Google Play Games e EOS."
        mod["file"] = dll.name
        mod["enabledByDefault"] = True
catalog.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print("EoUserAccount.dll SHA-256:", digest)
PY

echo "UserMods in-game log overlay source and references prepared."
