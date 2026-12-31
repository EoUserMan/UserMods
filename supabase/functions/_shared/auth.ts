import { createClient } from "npm:@supabase/supabase-js@2.89.0";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5.9.6";

export const GOOGLE_CLIENT_ID =
  "229679017402-kjalm0imngijq5q4vhesmsvqqgm2h5t7.apps.googleusercontent.com";

const GOOGLE_JWKS = createRemoteJWKSet(
  new URL("https://www.googleapis.com/oauth2/v3/certs"),
);

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

export function adminClient() {
  const url = Deno.env.get("SUPABASE_URL");
  const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}";
  let secretKey = "";
  try {
    const secretKeys = JSON.parse(secretKeysRaw);
    secretKey = String(secretKeys.default ?? "");
  } catch {
    secretKey = "";
  }
  secretKey ||= Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !secretKey) {
    throw new Error("Supabase server credentials are not configured.");
  }
  return createClient(url, secretKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

export type GoogleClaims = {
  sub: string;
  name: string;
  aud: string;
  iss: string;
  exp: number;
};

export async function verifyGoogleRequest(req: Request): Promise<GoogleClaims | null> {
  const header = req.headers.get("Authorization") ?? "";
  const match = /^Bearer\\s+(.+)$/i.exec(header);
  const token = match?.[1]?.trim() ?? "";
  if (token.length < 100 || token.length > 12000) return null;

  try {
    // Verify the JWT signature against Google's cached public keys instead of
    // making a tokeninfo network request on every queue/chat poll.
    const { payload } = await jwtVerify(token, GOOGLE_JWKS, {
      algorithms: ["RS256"],
      audience: GOOGLE_CLIENT_ID,
      issuer: ["accounts.google.com", "https://accounts.google.com"],
      clockTolerance: 5,
    });

    const sub = typeof payload.sub === "string" ? payload.sub : "";
    const aud = Array.isArray(payload.aud) ? payload.aud[0] : payload.aud;
    const iss = typeof payload.iss === "string" ? payload.iss : "";
    const exp = typeof payload.exp === "number" ? payload.exp : 0;

    if (
      !sub ||
      sub.length > 255 ||
      aud !== GOOGLE_CLIENT_ID ||
      (iss !== "accounts.google.com" && iss !== "https://accounts.google.com") ||
      !Number.isFinite(exp) ||
      exp <= Math.floor(Date.now() / 1000)
    ) {
      return null;
    }

    return {
      sub,
      name: String(payload.name ?? "").slice(0, 120),
      aud,
      iss,
      exp,
    };
  } catch {
    return null;
  }
}

export function normalizedFriendCode(value: unknown): string {
  return String(value ?? "").trim().toLowerCase();
}

export function validFriendCode(value: string): boolean {
  return /^[^#\s]{1,32}#[0-9]{4,8}$/.test(value);
}
