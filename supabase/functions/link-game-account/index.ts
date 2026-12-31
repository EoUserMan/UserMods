import { adminClient, corsHeaders, json, normalizedFriendCode, validFriendCode, verifyGoogleRequest } from "./_shared/auth.ts";

const OWNER_FRIEND_CODE = "closesense#5474";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Método não permitido." }, 405);

  const claims = await verifyGoogleRequest(req);
  if (!claims) return json({ error: "Login oficial expirado ou inválido. Entre novamente pelo site da Innersloth." }, 401);

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error();
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "Envie um Friend Code válido." }, 400);
  }

  const friendCode = String(body.friendCode ?? "").trim();
  if (!validFriendCode(friendCode)) {
    return json({ error: "Friend Code inválido. Use o formato Nome#1234." }, 422);
  }

  const displayName = String(claims.name || friendCode.split("#")[0]).trim().slice(0, 120);
  const normalized = normalizedFriendCode(friendCode);
  const isOwnerCode = normalized === normalizedFriendCode(OWNER_FRIEND_CODE);

  try {
    const supabase = adminClient();
    const { data: existing, error: readError } = await supabase
      .from("usermods_game_accounts")
      .select("google_sub, friend_code, display_name, role")
      .eq("google_sub", claims.sub)
      .maybeSingle();

    if (readError) {
      console.error("Account lookup failed:", readError.message);
      return json({ error: "Não foi possível consultar sua conta no Supabase." }, 500);
    }

    const { data: ownerClaim, error: ownerClaimReadError } = await supabase
      .from("usermods_owner_claim")
      .select("google_sub")
      .eq("id", true)
      .maybeSingle();

    if (ownerClaimReadError) {
      console.error("Owner claim lookup failed:", ownerClaimReadError.message);
      return json({ error: "Não foi possível consultar o proprietário." }, 500);
    }

    let ownerGoogleSub: string | null = ownerClaim?.google_sub ?? null;

    // The owner slot is permanent and tied to one Google subject. If the owner
    // changes their Friend Code, another account still cannot claim the owner role.
    if (isOwnerCode || (existing?.role === "owner" && ownerGoogleSub == null)) {
      if (ownerGoogleSub != null && ownerGoogleSub !== claims.sub) {
        return json({ error: "O Friend Code de proprietário já foi vinculado a outra conta Google." }, 409);
      }

      if (ownerGoogleSub == null) {
        const escapedCode = friendCode.replace(/[\\%_]/g, "\\$&");
        const { data: friendCodeOwner, error: friendCodeOwnerError } = await supabase
          .from("usermods_game_accounts")
          .select("google_sub")
          .ilike("friend_code", escapedCode)
          .maybeSingle();

        if (friendCodeOwnerError) {
          console.error("Owner Friend Code lookup failed:", friendCodeOwnerError.message);
          return json({ error: "Não foi possível verificar o Friend Code de proprietário." }, 500);
        }
        if (friendCodeOwner && friendCodeOwner.google_sub !== claims.sub) {
          return json({ error: "Esse Friend Code já está vinculado a outra conta." }, 409);
        }

        const { error: claimInsertError } = await supabase
          .from("usermods_owner_claim")
          .insert({ id: true, google_sub: claims.sub });

        if (claimInsertError) {
          if (claimInsertError.code === "23505") {
            const { data: racedClaim } = await supabase
              .from("usermods_owner_claim")
              .select("google_sub")
              .eq("id", true)
              .maybeSingle();
            if (racedClaim?.google_sub !== claims.sub) {
              return json({ error: "O Friend Code de proprietário já foi vinculado a outra conta Google." }, 409);
            }
            ownerGoogleSub = claims.sub;
          } else {
            console.error("Owner claim insert failed:", claimInsertError.message);
            return json({ error: "Não foi possível registrar o proprietário." }, 500);
          }
        } else {
          ownerGoogleSub = claims.sub;
        }
      }
    }

    const role: "owner" | "user" =
      existing?.role === "owner" || ownerGoogleSub === claims.sub
        ? "owner"
        : "user";

    if (existing) {
      const { error } = await supabase
        .from("usermods_game_accounts")
        .update({
          friend_code: friendCode,
          display_name: displayName,
          role,
          updated_at: new Date().toISOString(),
          last_seen_at: new Date().toISOString(),
        })
        .eq("google_sub", claims.sub);

      if (error) {
        if (error.code === "23505") {
          return json({ error: "Esse Friend Code já está vinculado a outra conta do UserMods." }, 409);
        }
        console.error("Account update failed:", error.message);
        return json({ error: "Não foi possível salvar seu Friend Code." }, 500);
      }
    } else {
      const { error } = await supabase
        .from("usermods_game_accounts")
        .insert({
          google_sub: claims.sub,
          friend_code: friendCode,
          display_name: displayName,
          role,
        });

      if (error) {
        if (error.code === "23505") {
          return json({ error: "Esse Friend Code já está vinculado a outra conta do UserMods." }, 409);
        }
        console.error("Account insert failed:", error.message);
        return json({ error: "Não foi possível criar sua identidade no Supabase." }, 500);
      }
    }

    return json({
      ok: true,
      profile: {
        friendCode,
        displayName,
        role,
        isOwner: role === "owner",
      },
    });
  } catch (error) {
    console.error("Account linking failed:", error instanceof Error ? error.message : "unknown");
    return json({ error: "O serviço de conta está temporariamente indisponível." }, 500);
  }
});
