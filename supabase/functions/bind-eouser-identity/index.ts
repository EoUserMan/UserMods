import { corsHeaders, json } from "../_shared/auth.ts";

Deno.serve((req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  return json({
    error: "Esta integração antiga foi encerrada. Entre pelo site oficial da Innersloth e vincule seu Friend Code no UserMods.",
  }, 410);
});
