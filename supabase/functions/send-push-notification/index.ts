// ============================================================
// PedalHub — send-push-notification Edge Function
//
// Triggered by a Supabase Database Webhook on:
//   Table: public.notifications
//   Event: INSERT
//
// What it does:
//   1. Reads the new notification row from the webhook payload
//   2. Looks up all FCM tokens for that user from device_tokens
//   3. Sends a push via Firebase Cloud Messaging (v1 REST API)
//   4. Cleans up any tokens that FCM reports as stale/invalid
//
// Environment variables (set in Supabase Dashboard → Edge Functions → Secrets):
//   SUPABASE_URL             — your project URL (auto-provided)
//   SUPABASE_SERVICE_ROLE_KEY — service role key (auto-provided)
//   FCM_SERVICE_ACCOUNT_JSON  — full JSON string of your Firebase service account
// ============================================================

import { createClient } from "npm:@supabase/supabase-js@2";

// ── Types ────────────────────────────────────────────────────────────────────

interface WebhookPayload {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  schema: string;
  record: NotificationRecord;
  old_record: null | NotificationRecord;
}

interface NotificationRecord {
  id: number;
  user_id: string;
  title: string;
  message: string;
  type: string;
  is_read: boolean;
  related_id: number | null;
  related_type: string | null;
  action_url: string | null;
  created_at: string;
}

interface DeviceToken {
  id: number;
  token: string;
  platform: "android" | "ios";
}

interface FcmSendResult {
  token: string;
  success: boolean;
  errorCode?: string;
}

// ── Main handler ─────────────────────────────────────────────────────────────

Deno.serve(async (req: Request) => {
  try {
    // Only accept POST from Supabase webhook
    if (req.method !== "POST") {
      return new Response("Method not allowed", { status: 405 });
    }

    const payload: WebhookPayload = await req.json();

    // Guard: only handle notification INSERTs
    if (payload.type !== "INSERT" || payload.table !== "notifications") {
      return new Response("Ignored", { status: 200 });
    }

    const notification = payload.record;

    // ── 1. Fetch device tokens for this user ─────────────────────────────
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    const { data: tokenRows, error: tokenError } = await supabase
      .from("device_tokens")
      .select("id, token, platform")
      .eq("user_id", notification.user_id);

    if (tokenError) {
      console.error("Failed to fetch device tokens:", tokenError);
      return new Response("Token fetch error", { status: 500 });
    }

    if (!tokenRows || tokenRows.length === 0) {
      console.log(`No device tokens for user ${notification.user_id}`);
      return new Response("No tokens", { status: 200 });
    }

    const tokens = tokenRows as DeviceToken[];

    // ── 2. Get Firebase access token ─────────────────────────────────────
    const accessToken = await getFirebaseAccessToken();

    // ── 3. Send to each device token ─────────────────────────────────────
    const projectId = getFirebaseProjectId();
    const results: FcmSendResult[] = await Promise.all(
      tokens.map((t) =>
        sendFcmMessage(
          accessToken,
          projectId,
          t.token,
          notification.title,
          notification.message,
          buildFcmData(notification)
        )
      )
    );

    // ── 4. Remove stale/invalid tokens ───────────────────────────────────
    const staleIds = results
      .filter((r) => !r.success && isStaleTokenError(r.errorCode))
      .map((r) => tokens.find((t) => t.token === r.token)?.id)
      .filter((id): id is number => id !== undefined);

    if (staleIds.length > 0) {
      await supabase
        .from("device_tokens")
        .delete()
        .in("id", staleIds);
      console.log(`Removed ${staleIds.length} stale token(s)`);
    }

    const successCount = results.filter((r) => r.success).length;
    console.log(
      `Push sent: ${successCount}/${tokens.length} succeeded for notification ${notification.id}`
    );

    return new Response(
      JSON.stringify({ sent: successCount, total: tokens.length }),
      { status: 200, headers: { "Content-Type": "application/json" } }
    );
  } catch (err) {
    console.error("Edge function error:", err);
    return new Response("Internal error", { status: 500 });
  }
});

// ── FCM helpers ──────────────────────────────────────────────────────────────

async function sendFcmMessage(
  accessToken: string,
  projectId: string,
  token: string,
  title: string,
  body: string,
  data: Record<string, string>
): Promise<FcmSendResult> {
  try {
    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title, body },
            data,
            android: {
              priority: "high",
              notification: {
                channel_id: "pedalhub_notifications",  // matches Flutter channel
                click_action: "FLUTTER_NOTIFICATION_CLICK",
              },
            },
            apns: {
              payload: {
                aps: {
                  alert: { title, body },
                  badge: 1,
                  sound: "default",
                },
              },
            },
          },
        }),
      }
    );

    if (res.ok) {
      return { token, success: true };
    }

    const errBody = await res.json();
    const errorCode = errBody?.error?.details?.[0]?.errorCode ?? errBody?.error?.message;
    console.error(`FCM error for token ...${token.slice(-8)}:`, errorCode);
    return { token, success: false, errorCode };
  } catch (err) {
    console.error("FCM network error:", err);
    return { token, success: false, errorCode: "NETWORK_ERROR" };
  }
}

// Build the FCM data payload so Flutter can deep-link to the right screen
function buildFcmData(n: NotificationRecord): Record<string, string> {
  const data: Record<string, string> = {
    notification_id: String(n.id),
    type: n.type,
  };
  if (n.related_id)   data.related_id   = String(n.related_id);
  if (n.related_type) data.related_type = n.related_type;
  if (n.action_url)   data.action_url   = n.action_url;
  return data;
}

function isStaleTokenError(code?: string): boolean {
  if (!code) return false;
  return [
    "UNREGISTERED",
    "INVALID_ARGUMENT",
    "registration-token-not-registered",
  ].some((e) => code.includes(e));
}

// ── Firebase Auth (service account → OAuth2 access token) ───────────────────

let _cachedToken: string | null = null;
let _tokenExpiry = 0;

async function getFirebaseAccessToken(): Promise<string> {
  // Re-use cached token until 5 min before expiry
  if (_cachedToken && Date.now() < _tokenExpiry - 300_000) {
    return _cachedToken;
  }

  const serviceAccountJson = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
  if (!serviceAccountJson) {
    throw new Error("FCM_SERVICE_ACCOUNT_JSON secret is not set");
  }

  const sa = JSON.parse(serviceAccountJson);
  const now = Math.floor(Date.now() / 1000);

  const header  = btoa(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = btoa(
    JSON.stringify({
      iss: sa.client_email,
      sub: sa.client_email,
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
    })
  );

  const sigInput  = `${header}.${payload}`;
  const privateKey = await importPrivateKey(sa.private_key);
  const signature  = await signRs256(sigInput, privateKey);
  const jwt = `${sigInput}.${signature}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion:  jwt,
    }),
  });

  const tokenData = await tokenRes.json();
  _cachedToken = tokenData.access_token;
  _tokenExpiry = Date.now() + tokenData.expires_in * 1000;
  return _cachedToken!;
}

function getFirebaseProjectId(): string {
  const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT_JSON")!);
  return sa.project_id;
}

async function importPrivateKey(pem: string): Promise<CryptoKey> {
  const pemBody = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\n/g, "");
  const der = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );
}

async function signRs256(input: string, key: CryptoKey): Promise<string> {
  const encoded = new TextEncoder().encode(input);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, encoded);
  return btoa(String.fromCharCode(...new Uint8Array(sig)))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=/g, "");
}