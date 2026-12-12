# UserMods AI Mod Converter

This first backend stage connects authenticated UserMods accounts to the OpenAI Responses API without putting the OpenAI key in the Android APK.

## Supabase secret

In the Supabase project dashboard, add the Edge Function secret:

- Name: `OPENAI_API_KEY`
- Value: a newly generated OpenAI API key

Optional:
- `OPENAI_MODEL`: model identifier enabled for the OpenAI project. If omitted, the function uses `gpt-6.2-astra`.

Never commit the OpenAI key to GitHub or put it in Flutter/Dart code. If a key was pasted into a chat, revoke it and create a replacement.

## Deploy

Install and authenticate the Supabase CLI, link the existing project, then deploy:

```sh
supabase login
supabase link --project-ref hgfegckrukgzrlluoqnp
supabase functions deploy ai-mod-analyze
```

The function uses the Supabase-provided `SUPABASE_URL` and `SUPABASE_ANON_KEY` environment variables. It verifies the caller's Supabase access token before sending source code to OpenAI.

## Request

POST to:

```
https://hgfegckrukgzrlluoqnp.supabase.co/functions/v1/ai-mod-analyze
```

Headers:

```
Authorization: Bearer <SUPABASE_USER_ACCESS_TOKEN>
Content-Type: application/json
apikey: <SUPABASE_PUBLISHABLE_KEY>
```

Body:

```json
{
  "mod_name": "ExampleMod",
  "target_runtime": "Android ARM64 + FusionCore/BepInEx",
  "dependencies": ["BepInEx", "Harmony", "Il2CppInterop"],
  "source_code": "..."
}
```

The source code limit is 60,000 characters per request. Split larger projects into files and analyze them in controlled batches.

## Current scope and limitations

This function performs compatibility analysis only. It does not accept or decompile arbitrary DLL binaries, execute uploaded code, rewrite an entire project, compile assemblies, or guarantee behavioral equivalence. The next stages are a Flutter client, safe source-project upload, controlled code patch generation, an Android-compatible build worker, tests, and a persistent cache keyed by source hash + game/runtime versions.

A Windows x86 native DLL or Windows-only native dependency cannot be made Android ARM64-compatible merely by changing the managed assembly target. Mods using platform-specific APIs may require a real port.
