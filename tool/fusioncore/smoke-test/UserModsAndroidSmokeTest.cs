using BepInEx;
using BepInEx.Unity.IL2CPP;

namespace EoUser.UserMods.AndroidSmokeTest;

[BepInPlugin("com.eouser.usermods.android.smoketest", "UserMods Android Runtime Smoke Test", "1.0.0")]
public sealed class UserModsAndroidSmokeTest : BasePlugin
{
    public override void Load()
    {
        Log.LogInfo("USERMODS_ANDROID_RUNTIME_SMOKE_TEST: PLUGIN_LOADED");
        Log.LogInfo("UserMods Android runtime reached BepInEx plugin initialization.");
    }
}
