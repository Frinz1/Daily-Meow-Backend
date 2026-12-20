// Daily Meow — Supabase Edge Function: delete-account
// Satisfies Apple App Store Guideline 5.1.1(v) + 4.8 (Apple token revocation)
// and Google Play / GDPR / PH RA 10173 Right to Erasure.
//
// Required secrets (set via `supabase secrets set`, NEVER commit!):
//   SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
// Optional (required before iOS App Store release if Sign in with Apple enabled):
//   APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_CLIENT_ID, APPLE_PRIVATE_KEY_P8

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) {
      return json({ error: "UNAUTHORIZED" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    // 1. Verify caller identity with their JWT (never trust body user_id!)
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return json({ error: "INVALID_TOKEN" }, 401);
    }
    const userId = userData.user.id;

    // 2. Optional Sign in with Apple refresh-token revocation (when client provides token)
    let body: { apple_refresh_token?: string } = {};
    try {
      body = await req.json();
    } catch {
      body = {};
    }
    if (body.apple_refresh_token) {
      await revokeAppleTokenIfConfigured(body.apple_refresh_token);
    }

    // 3. Service-role erasure (respects app.allow_erasure trigger gate + anonymized audit!)
    const adminClient = createClient(supabaseUrl, serviceKey);
    const { error: eraseErr } = await adminClient.rpc("erase_user_data", {
      p_user_id: userId,
    });
    if (eraseErr) {
      console.error("erase_user_data failed", eraseErr.code);
      return json({ error: "ERASURE_FAILED" }, 500);
    }

    // 4. Permanently delete auth.users record (cascades remaining user rows)
    const { error: delErr } = await adminClient.auth.admin.deleteUser(userId);
    if (delErr) {
      console.error("auth.admin.deleteUser failed", delErr.message);
      return json({ error: "AUTH_DELETE_FAILED" }, 500);
    }

    return json({ status: "deleted" }, 200);
  } catch (err) {
    console.error("delete-account unexpected error", err instanceof Error ? err.message : "unknown");
    return json({ error: "INTERNAL_ERROR" }, 500);
  }
});

async function revokeAppleTokenIfConfigured(refreshToken: string): Promise<void> {
  const clientId = Deno.env.get("APPLE_CLIENT_ID");
  const clientSecret = await buildAppleClientSecret();
  if (!clientId || !clientSecret) return;

  const form = new URLSearchParams({
    client_id: clientId,
    client_secret: clientSecret,
    token: refreshToken,
    token_type_hint: "refresh_token",
  });

  const resp = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
  if (!resp.ok) {
    console.error("Apple revoke returned HTTP", resp.status);
  }
}

async function buildAppleClientSecret(): Promise<string | null> {
  const teamId = Deno.env.get("APPLE_TEAM_ID");
  const keyId = Deno.env.get("APPLE_KEY_ID");
  const clientId = Deno.env.get("APPLE_CLIENT_ID");
  const p8Pem = Deno.env.get("APPLE_PRIVATE_KEY_P8");
  if (!teamId || !keyId || !clientId || !p8Pem) return null;

  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: "ES256", kid: keyId }));
  const payload = base64Url(JSON.stringify({
    iss: teamId,
    iat: now,
    exp: now + 300,
    aud: "https://appleid.apple.com",
    sub: clientId,
  }));
  const signingInput = `${header}.${payload}`;

  const pemBody = p8Pem
    .replace(/\\n/g, "\n")
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s+/g, "");
  const keyBytes = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    keyBytes,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(signingInput)),
  );
  return `${signingInput}.${base64UrlBytes(sig)}`;
}

function base64Url(str: string): string {
  return base64UrlBytes(new TextEncoder().encode(str));
}

function base64UrlBytes(bytes: Uint8Array): string {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function json(body: Record<string, unknown>, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
