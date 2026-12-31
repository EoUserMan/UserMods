import { adminClient, corsHeaders, json, verifyGoogleRequest } from "./_shared/auth.ts";

type Account = {
  google_sub: string;
  friend_code: string;
  display_name: string;
  role: "owner" | "user";
};

async function getAccount(db: any, sub: string): Promise<Account | null> {
  const { data, error } = await db
    .from("usermods_game_accounts")
    .select("google_sub,friend_code,display_name,role")
    .eq("google_sub", sub)
    .maybeSingle();
  if (error) throw error;
  return data as Account | null;
}

async function getActiveRoom(db: any): Promise<any | null> {
  const { data, error } = await db
    .from("usermods_rooms")
    .select("*")
    .eq("active", true)
    .maybeSingle();
  if (error) throw error;
  return data;
}

async function addAudit(
  db: any,
  roomId: string | null,
  actorSub: string | null,
  action: string,
  targetSub = "",
  targetFriendCode = "",
  reason = "",
) {
  await db.from("usermods_audit").insert({
    room_id: roomId,
    actor_sub: actorSub,
    action,
    target_sub: targetSub || null,
    target_friend_code: targetFriendCode,
    reason,
  });
}

async function isStaff(db: any, sub: string, ownerSub: string): Promise<boolean> {
  if (sub === ownerSub) return true;
  const { data, error } = await db
    .from("usermods_moderators")
    .select("moderator_sub")
    .eq("moderator_sub", sub)
    .eq("assigned_by", ownerSub)
    .eq("active", true)
    .maybeSingle();
  if (error) throw error;
  return !!data;
}

async function accountByFriendCode(db: any, friendCode: string): Promise<Account | null> {
  if (!/^[^#\s]{1,32}#[0-9]{4,8}$/.test(friendCode)) return null;
  const pattern = friendCode
    .replaceAll("\\", "\\\\")
    .replaceAll("%", "\\%")
    .replaceAll("_", "\\_");
  const { data, error } = await db
    .from("usermods_game_accounts")
    .select("google_sub,friend_code,display_name,role")
    .ilike("friend_code", pattern)
    .maybeSingle();
  if (error) throw error;
  return data as Account | null;
}

async function ensureNotBanned(db: any, sub: string): Promise<string | null> {
  const { data, error } = await db
    .from("usermods_bans")
    .select("reason")
    .eq("target_sub", sub)
    .maybeSingle();
  if (error) throw error;
  return data ? (data.reason || "Sua conta está bloqueada do Jogar Comigo.") : null;
}

async function clearCurrentIfMatches(db: any, room: any, sub: string) {
  if (room?.current_caller_sub !== sub) return;
  await db.from("usermods_rooms").update({
    current_queue_entry_id: null,
    current_caller_sub: null,
    current_call_started_at: null,
    current_call_deadline: null,
  }).eq("id", room.id);
  await db.rpc("usermods_queue_advance", {
    p_room_id: room.id,
    p_skip_current: false,
  });
}

async function state(db: any, account: Account) {
  let room = await getActiveRoom(db);
  if (!room) {
    const { data: moderator } = await db.from("usermods_moderators")
      .select("moderator_sub").eq("moderator_sub", account.google_sub)
      .eq("active", true).maybeSingle();
    return {
      room: null,
      queue: [],
      messages: [],
      position: 0,
      currentCallerFriendCode: "",
      currentCallerName: "",
      callSecondsRemaining: 0,
      needsManualFallback: false,
      isOwner: account.role === "owner",
      isModerator: !!moderator,
      moderators: [],
      audit: [],
      reports: [],
    };
  }

  // The ten-second call is advanced transactionally. A player who misses the
  // window goes to the end of the queue; a player who requested help stays put.
  await db.rpc("usermods_queue_advance", {
    p_room_id: room.id,
    p_skip_current: false,
  });
  room = await getActiveRoom(db);

  const { data: entries, error: queueError } = await db
    .from("usermods_queue_entries")
    .select("id,google_sub,status,joined_at,called_at")
    .eq("room_id", room.id)
    .in("status", ["waiting", "called", "needs_help"])
    .order("joined_at", { ascending: true });
  if (queueError) throw queueError;

  const { data: messageRows, error: messageError } = await db
    .from("usermods_messages")
    .select("id,sender_sub,display_name,friend_code,message_text,is_system,created_at")
    .eq("room_id", room.id)
    .eq("is_deleted", false)
    .order("created_at", { ascending: true })
    .limit(80);
  if (messageError) throw messageError;

  const { data: moderatorRows, error: moderatorsError } = await db
    .from("usermods_moderators")
    .select("moderator_sub")
    .eq("assigned_by", room.owner_sub)
    .eq("active", true);
  if (moderatorsError) throw moderatorsError;

  const activeEntries = entries ?? [];
  const subs = [...new Set([
    ...activeEntries.map((x: any) => String(x.google_sub)),
    ...((messageRows ?? []).map((x: any) => String(x.sender_sub ?? "")).filter(Boolean)),
    ...(moderatorRows ?? []).map((x: any) => String(x.moderator_sub)),
    String(room.current_caller_sub ?? ""),
  ].filter(Boolean))];

  const profiles = new Map<string, Account>();
  if (subs.length) {
    const { data: people, error: peopleError } = await db
      .from("usermods_game_accounts")
      .select("google_sub,friend_code,display_name,role")
      .in("google_sub", subs);
    if (peopleError) throw peopleError;
    for (const person of people ?? []) profiles.set(person.google_sub, person as Account);
  }

  const queue = activeEntries.map((entry: any, index: number) => {
    const player = profiles.get(entry.google_sub);
    return {
      id: entry.id,
      googleSub: entry.google_sub,
      friendCode: player?.friend_code ?? "",
      displayName: player?.display_name || player?.friend_code || "Jogador",
      status: entry.status,
      position: index + 1,
    };
  });

  const current = activeEntries.find((entry: any) => entry.id === room.current_queue_entry_id);
  const currentProfile = room.current_caller_sub
    ? profiles.get(room.current_caller_sub)
    : undefined;
  const deadlineMs = room.current_call_deadline
    ? new Date(room.current_call_deadline).getTime()
    : 0;
  const secondsRemaining = Math.max(0, Math.ceil((deadlineMs - Date.now()) / 1000));

  const { data: auditRows, error: auditError } = await db
    .from("usermods_audit")
    .select("action,target_friend_code,reason,created_at")
    .eq("room_id", room.id)
    .order("created_at", { ascending: false })
    .limit(12);
  if (auditError) throw auditError;

  const { data: reportRows, error: reportsError } = await db
    .from("usermods_reports")
    .select("id,reason,status,created_at")
    .eq("room_id", room.id)
    .eq("status", "open")
    .order("created_at", { ascending: false })
    .limit(20);
  if (reportsError) throw reportsError;

  const { data: myModerator } = await db.from("usermods_moderators")
    .select("moderator_sub")
    .eq("moderator_sub", account.google_sub)
    .eq("assigned_by", room.owner_sub)
    .eq("active", true)
    .maybeSingle();

  return {
    room: {
      id: room.id,
      lobbyCode: room.lobby_code,
      maxPlayers: room.max_players,
      ownerSub: room.owner_sub,
    },
    queue,
    messages: (messageRows ?? []).map((message: any) => ({
      id: message.id,
      displayName: message.display_name || "Sistema",
      friendCode: message.friend_code,
      text: message.message_text,
      system: message.is_system,
      createdAt: message.created_at,
    })),
    position: queue.find((entry: any) => entry.googleSub === account.google_sub)?.position ?? 0,
    currentCallerFriendCode: currentProfile?.friend_code ?? "",
    currentCallerName: currentProfile?.display_name ?? currentProfile?.friend_code ?? "",
    callSecondsRemaining: secondsRemaining,
    needsManualFallback: current?.status === "needs_help",
    isOwner: room.owner_sub === account.google_sub,
    isModerator: room.owner_sub === account.google_sub || !!myModerator,
    moderators: (moderatorRows ?? []).map((row: any) =>
      profiles.get(row.moderator_sub)?.friend_code ?? row.moderator_sub
    ),
    audit: (auditRows ?? []).map((row: any) => ({
      action: row.action,
      targetFriendCode: row.target_friend_code,
      reason: row.reason,
      createdAt: row.created_at,
    })),
    reports: room.owner_sub === account.google_sub || !!myModerator
      ? reportRows ?? []
      : [],
  };
}

async function routeAction(db: any, account: Account, action: string, body: Record<string, unknown>) {
  const room = await getActiveRoom(db);
  const owner = account.role === "owner" || room?.owner_sub === account.google_sub;
  const staff = room ? await isStaff(db, account.google_sub, room.owner_sub) : owner;
  const blocked = await ensureNotBanned(db, account.google_sub);

  if (action === "state") return await state(db, account);

  if (action === "room/open") {
    if (!owner) return { status: 403, data: { error: "Somente o proprietário pode abrir uma sala." } };
    const lobbyCode = String(body.lobbyCode ?? "").trim().toUpperCase();
    const maxPlayers = Number(body.maxPlayers ?? 15);
    if (!/^[A-Z0-9]{4,6}$/.test(lobbyCode)) {
      return { status: 422, data: { error: "Código da sala inválido. Use de 4 a 6 caracteres." } };
    }
    if (!Number.isInteger(maxPlayers) || maxPlayers < 4 || maxPlayers > 15) {
      return { status: 422, data: { error: "O limite deve estar entre 4 e 15 jogadores." } };
    }
    if (room) return { status: 409, data: { error: "Já existe uma sala aberta." } };
    const { data, error } = await db.from("usermods_rooms")
      .insert({ owner_sub: account.google_sub, lobby_code: lobbyCode, max_players: maxPlayers })
      .select("id,lobby_code,max_players").single();
    if (error) {
      if (error.code === "23505") return { status: 409, data: { error: "Já existe outra sala aberta." } };
      throw error;
    }
    await db.from("usermods_messages").insert({
      room_id: data.id, sender_sub: null, display_name: "UserMods",
      friend_code: "", message_text: "O anfitrião abriu uma sala. Entre na fila para participar.",
      is_system: true,
    });
    return { ok: true };
  }

  if (action === "room/close") {
    if (!room) return { status: 404, data: { error: "Não há sala aberta." } };
    if (room.owner_sub !== account.google_sub) {
      return { status: 403, data: { error: "Somente o anfitrião pode encerrar a sala." } };
    }
    await db.from("usermods_rooms").update({
      active: false, closed_at: new Date().toISOString(),
      current_queue_entry_id: null, current_caller_sub: null,
      current_call_started_at: null, current_call_deadline: null,
    }).eq("id", room.id);
    await db.from("usermods_queue_entries")
      .update({ status: "left" })
      .eq("room_id", room.id)
      .in("status", ["waiting", "called", "needs_help"]);
    await addAudit(db, room.id, account.google_sub, "room_close", "", "", "Sala encerrada pelo anfitrião.");
    return { ok: true };
  }

  if (!room) return { status: 404, data: { error: "Nenhuma sala está aberta no momento." } };

  if (action === "queue/join") {
    if (blocked) return { status: 403, data: { error: blocked } };
    const { data, error } = await db.rpc("usermods_queue_join", {
      p_room_id: room.id,
      p_google_sub: account.google_sub,
    });
    if (error) throw error;
    if (data?.ok === false) return { status: 409, data: { error: data.error } };
    return { ok: true };
  }

  if (action === "queue/leave") {
    const { data: current } = await db.from("usermods_queue_entries")
      .select("id,status")
      .eq("room_id", room.id).eq("google_sub", account.google_sub)
      .in("status", ["waiting", "called", "needs_help"]).maybeSingle();
    if (!current) return { ok: true };
    await db.from("usermods_queue_entries").update({ status: "left" }).eq("id", current.id);
    if (current.status === "called" || current.status === "needs_help") {
      await db.from("usermods_rooms").update({
        current_queue_entry_id: null, current_caller_sub: null,
        current_call_started_at: null, current_call_deadline: null,
      }).eq("id", room.id);
      await db.rpc("usermods_queue_advance", { p_room_id: room.id, p_skip_current: false });
    }
    return { ok: true };
  }

  if (action === "queue/confirm") {
    if (room.current_caller_sub !== account.google_sub) {
      return { status: 409, data: { error: "Esta chamada não pertence à sua conta." } };
    }
    const joined = body.joined === true;
    const { data: current, error: currentError } = await db.from("usermods_queue_entries")
      .select("id,status")
      .eq("id", room.current_queue_entry_id)
      .maybeSingle();
    if (currentError) throw currentError;
    if (!current || !["called", "needs_help"].includes(current.status)) {
      return { status: 409, data: { error: "A chamada já foi encerrada." } };
    }
    if (!joined) {
      await db.from("usermods_queue_entries").update({ status: "needs_help" }).eq("id", current.id);
      return { ok: true };
    }
    await db.from("usermods_queue_entries").update({
      status: "completed", completed_at: new Date().toISOString(),
    }).eq("id", current.id);
    await db.from("usermods_rooms").update({
      current_queue_entry_id: null, current_caller_sub: null,
      current_call_started_at: null, current_call_deadline: null,
    }).eq("id", room.id);
    await db.rpc("usermods_queue_advance", { p_room_id: room.id, p_skip_current: false });
    return { ok: true };
  }

  if (action === "queue/next") {
    if (!staff) return { status: 403, data: { error: "Somente o anfitrião ou um moderador pode avançar a fila." } };
    await db.rpc("usermods_queue_advance", { p_room_id: room.id, p_skip_current: true });
    await addAudit(db, room.id, account.google_sub, "queue_next", "", "", "Chamada avançada pela moderação.");
    return { ok: true };
  }

  if (action === "chat/send") {
    if (blocked) return { status: 403, data: { error: blocked } };
    const message = String(body.message ?? "").trim();
    if (!message || message.length > 280) {
      return { status: 422, data: { error: "A mensagem deve ter entre 1 e 280 caracteres." } };
    }
    if (/(https?:\/\/|www\.)/i.test(message)) {
      return { status: 422, data: { error: "Links não são permitidos no chat da fila." } };
    }
    const { data: mute } = await db.from("usermods_mutes")
      .select("expires_at").eq("room_id", room.id)
      .eq("target_sub", account.google_sub)
      .gt("expires_at", new Date().toISOString()).maybeSingle();
    if (mute) return { status: 403, data: { error: "Você está silenciado nesta sala até o prazo terminar." } };

    const since = new Date(Date.now() - 10000).toISOString();
    const { count, error: rateError } = await db.from("usermods_messages")
      .select("id", { count: "exact", head: true })
      .eq("room_id", room.id).eq("sender_sub", account.google_sub)
      .gte("created_at", since);
    if (rateError) throw rateError;
    if ((count ?? 0) >= 4) {
      return { status: 429, data: { error: "Você enviou muitas mensagens. Aguarde alguns segundos." } };
    }

    const { error } = await db.from("usermods_messages").insert({
      room_id: room.id,
      sender_sub: account.google_sub,
      display_name: account.display_name || account.friend_code,
      friend_code: account.friend_code,
      message_text: message,
    });
    if (error) throw error;
    return { ok: true };
  }

  if (action === "chat/report") {
    const messageId = String(body.messageId ?? "");
    const reason = String(body.reason ?? "Mensagem inadequada.").slice(0, 300);
    const { data: message, error } = await db.from("usermods_messages")
      .select("sender_sub").eq("id", messageId).eq("room_id", room.id).maybeSingle();
    if (error) throw error;
    if (!message || !message.sender_sub) {
      return { status: 404, data: { error: "Mensagem não encontrada." } };
    }
    if (message.sender_sub === account.google_sub) {
      return { status: 422, data: { error: "Você não pode denunciar sua própria mensagem." } };
    }
    const { error: reportInsertError } = await db.from("usermods_reports").insert({
      room_id: room.id, message_id: messageId,
      reporter_sub: account.google_sub, target_sub: message.sender_sub, reason,
    });
    if (reportInsertError?.code === "23505") {
      return { status: 409, data: { error: "Você já denunciou esta mensagem." } };
    }
    if (reportInsertError) throw reportInsertError;
    return { ok: true };
  }


  if (action === "reports/review") {
    if (!staff) return { status: 403, data: { error: "Ação disponível apenas para a moderação." } };
    const reportId = String(body.reportId ?? "");
    const { data: report, error: reportError } = await db
      .from("usermods_reports")
      .select("id,target_sub,reason")
      .eq("id", reportId)
      .eq("room_id", room.id)
      .eq("status", "open")
      .maybeSingle();
    if (reportError) throw reportError;
    if (!report) return { status: 404, data: { error: "Denúncia não encontrada ou já revisada." } };
    const { error: updateError } = await db
      .from("usermods_reports")
      .update({ status: "reviewed" })
      .eq("id", reportId)
      .eq("room_id", room.id);
    if (updateError) throw updateError;
    await addAudit(
      db, room.id, account.google_sub, "report_review",
      String(report.target_sub ?? ""), "", "Denúncia revisada pela moderação.",
    );
    return { ok: true };
  }

  if (action.startsWith("moderation/")) {
    if (!staff) return { status: 403, data: { error: "Ação disponível apenas para a moderação." } };
    const moderation = action.substring("moderation/".length);
    if (moderation === "delete") {
      const messageId = String(body.messageId ?? "");
      const { data: message } = await db.from("usermods_messages")
        .select("id,friend_code,sender_sub").eq("id", messageId).eq("room_id", room.id).maybeSingle();
      if (!message) return { status: 404, data: { error: "Mensagem não encontrada." } };
      await db.from("usermods_messages").update({ is_deleted: true }).eq("id", messageId);
      await addAudit(db, room.id, account.google_sub, "chat_delete", message.sender_sub ?? "", message.friend_code, "Mensagem removida.");
      return { ok: true };
    }

    const targetFriendCode = String(body.targetFriendCode ?? "").trim();
    const target = await accountByFriendCode(db, targetFriendCode);
    if (!target) return { status: 404, data: { error: "Jogador não encontrado pelo Friend Code." } };
    if (target.google_sub === room.owner_sub || target.role === "owner") {
      return { status: 403, data: { error: "O proprietário não pode ser moderado por este painel." } };
    }
    if (moderation === "mute") {
      const minutes = Math.min(1440, Math.max(1, Number(body.minutes ?? 10)));
      await db.from("usermods_mutes").upsert({
        room_id: room.id, target_sub: target.google_sub,
        created_by: account.google_sub, reason: "Ação aplicada pela moderação.",
        expires_at: new Date(Date.now() + minutes * 60000).toISOString(),
      }, { onConflict: "room_id,target_sub" });
      await addAudit(db, room.id, account.google_sub, "mute", target.google_sub, target.friend_code, "Silenciado por " + minutes + " minuto(s).");
      return { ok: true };
    }
    if (moderation === "kick" || moderation === "ban") {
      if (moderation === "ban") {
        await db.from("usermods_bans").upsert({
          target_sub: target.google_sub, created_by: account.google_sub,
          reason: "Bloqueado do Jogar Comigo.",
        }, { onConflict: "target_sub" });
      }
      await db.from("usermods_queue_entries")
        .update({ status: "kicked" })
        .eq("room_id", room.id).eq("google_sub", target.google_sub)
        .in("status", ["waiting", "called", "needs_help"]);
      if (room.current_caller_sub === target.google_sub) {
        await db.from("usermods_rooms").update({
          current_queue_entry_id: null, current_caller_sub: null,
          current_call_started_at: null, current_call_deadline: null,
        }).eq("id", room.id);
        await db.rpc("usermods_queue_advance", { p_room_id: room.id, p_skip_current: false });
      }
      await addAudit(db, room.id, account.google_sub, moderation, target.google_sub, target.friend_code,
        moderation === "ban" ? "Bloqueado do Jogar Comigo." : "Removido da fila.");
      return { ok: true };
    }
    return { status: 404, data: { error: "Ação de moderação desconhecida." } };
  }

  if (action === "moderators") {
    if (room.owner_sub !== account.google_sub) {
      return { status: 403, data: { error: "Somente EoUser pode nomear ou remover moderadores." } };
    }
    const friendCode = String(body.friendCode ?? "").trim();
    const target = await accountByFriendCode(db, friendCode);
    if (!target) return { status: 404, data: { error: "Nenhuma conta foi encontrada para esse Friend Code." } };
    if (target.google_sub === account.google_sub || target.role === "owner") {
      return { status: 422, data: { error: "Essa conta não pode ser adicionada como moderador." } };
    }
    if (body.enabled === true) {
      const { error } = await db.from("usermods_moderators").upsert({
        moderator_sub: target.google_sub,
        assigned_by: account.google_sub,
        active: true,
      }, { onConflict: "moderator_sub" });
      if (error) throw error;
      await addAudit(db, room.id, account.google_sub, "moderator_add", target.google_sub, target.friend_code, "Moderador nomeado pelo proprietário.");
    } else {
      await db.from("usermods_moderators").update({ active: false })
        .eq("moderator_sub", target.google_sub);
      await addAudit(db, room.id, account.google_sub, "moderator_remove", target.google_sub, target.friend_code, "Moderador removido pelo proprietário.");
    }
    return { ok: true };
  }

  return { status: 404, data: { error: "Ação desconhecida." } };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Método não permitido." }, 405);

  const claims = await verifyGoogleRequest(req);
  if (!claims) return json({ error: "Login do Google expirou. Entre novamente pelo site oficial da Innersloth." }, 401);

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error();
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "Solicitação inválida." }, 400);
  }

  const action = String(body.action ?? "");
  if (!/^(state|room\/(open|close)|queue\/(join|leave|confirm|next)|chat\/(send|report)|reports\/review|moderation\/(delete|mute|kick|ban)|moderators)$/.test(action)) {
    return json({ error: "Ação desconhecida." }, 404);
  }

  try {
    const db = adminClient();
    const account = await getAccount(db, claims.sub);
    if (!account) {
      return json({ error: "Vincule seu Friend Code antes de usar o Jogar Comigo.", needsFriendCode: true }, 409);
    }

    const result = await routeAction(db, account, action, body);
    const status = Number((result as any)?.status ?? 200);
    const data = (result as any)?.data ?? result;
    return json(data, status);
  } catch (error) {
    console.error("Community request failed:", error instanceof Error ? error.message : "unknown");
    return json({ error: "Não foi possível concluir a ação no servidor. Tente novamente." }, 500);
  }
});
