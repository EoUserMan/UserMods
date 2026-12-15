import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") {
    return Response.json({ error: "Método não permitido." }, { status: 405, headers: cors });
  }

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.startsWith("Bearer ")
    ? authorization.slice("Bearer ".length).trim()
    : "";

  if (!url || !serviceKey) {
    return Response.json({ error: "Configuração do servidor ausente." }, { status: 503, headers: cors });
  }
  if (!token) {
    return Response.json({ error: "Sessão obrigatória." }, { status: 401, headers: cors });
  }

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: { user }, error: authError } = await admin.auth.getUser(token);
  if (authError || !user) {
    return Response.json({ error: "Sessão inválida." }, { status: 401, headers: cors });
  }
  if (user.app_metadata?.role !== "owner") {
    return Response.json({ error: "Somente o proprietário pode revisar solicitações CC." }, { status: 403, headers: cors });
  }

  let body: { request_id?: string; decision?: string; user_id?: string };
  try {
    body = await req.json();
  } catch {
    return Response.json({ error: "Corpo da solicitação inválido." }, { status: 400, headers: cors });
  }

  const decision = body.decision;
  const requestId = body.request_id ?? null;
  const targetUserId = body.user_id ?? null;

  if (!["approved", "rejected", "revoked"].includes(decision ?? "")) {
    return Response.json({ error: "Decisão inválida." }, { status: 400, headers: cors });
  }
  if (decision === "revoked") {
    if (typeof targetUserId !== "string" || !/^[0-9a-f-]{36}$/i.test(targetUserId)) {
      return Response.json({ error: "user_id inválido para revogação." }, { status: 400, headers: cors });
    }
  } else if (typeof requestId !== "string" || !/^[0-9a-f-]{36}$/i.test(requestId)) {
    return Response.json({ error: "request_id inválido." }, { status: 400, headers: cors });
  }

  const { data, error } = await admin.rpc("review_cc_request", {
    p_request_id: requestId,
    p_decision: decision,
    p_reviewer_id: user.id,
    p_target_user_id: targetUserId,
  });

  if (error) {
    const status = error.code === "P0002" ? 409 : error.code === "22023" ? 400 : 500;
    return Response.json(
      { error: status === 409 ? "Solicitação inexistente ou já revisada." : "Não foi possível atualizar a autorização CC." },
      { status, headers: cors },
    );
  }

  return Response.json({ success: true, result: data }, { headers: cors });
});
