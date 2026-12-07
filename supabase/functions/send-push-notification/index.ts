import { serve } from "https://deno.land/std@0.131.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const cleaned = pem
    .replace(/\\n/g, "\n")
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(cleaned);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

interface ServiceAccountConfig {
  projectId: string;
  clientEmail: string;
  privateKey: string;
}

function loadFirebaseConfig(): ServiceAccountConfig | null {
  const jsonRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON")?.trim();
  if (jsonRaw) {
    try {
      const parsed = JSON.parse(jsonRaw);
      if (parsed.project_id && parsed.client_email && parsed.private_key) {
        return {
          projectId: String(parsed.project_id),
          clientEmail: String(parsed.client_email),
          privateKey: String(parsed.private_key),
        };
      }
    } catch (_) {
      // Fall through to individual environment variables
    }
  }

  const projectId = Deno.env.get("FIREBASE_PROJECT_ID")?.trim();
  const clientEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL")?.trim();
  const privateKey = Deno.env.get("FIREBASE_PRIVATE_KEY")?.trim();

  if (projectId && clientEmail && privateKey) {
    return { projectId, clientEmail, privateKey };
  }
  return null;
}

async function getFirebaseAccessToken(config: ServiceAccountConfig): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: config.clientEmail,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );

  const unsignedJwt = `${header}.${claimSet}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(config.privateKey),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedJwt),
  );
  const assertion = `${unsignedJwt}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  const tokenData = await tokenRes.json();
  if (!tokenRes.ok || !tokenData.access_token) {
    throw new Error(tokenData.error_description || tokenData.error || "OAuth token fetch failed");
  }
  return String(tokenData.access_token);
}

const URGENT_TYPES = new Set([
  "booking_request",
  "booking_new",
  "reschedule_request",
  "addon_request",
]);

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ success: false, error: "Missing Authorization header" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!supabaseUrl || !serviceRoleKey) {
      return jsonResponse({ success: false, error: "Supabase server credentials missing." }, 500);
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);
    const token = authHeader.replace("Bearer ", "").trim();
    const {
      data: { user },
      error: authErr,
    } = await supabase.auth.getUser(token);

    if (authErr || !user) {
      return jsonResponse({ success: false, error: "Unauthorized caller" }, 401);
    }

    const body = await req.json();
    const title = String(body?.title ?? "Trimso").trim();
    const messageBody = String(body?.body ?? body?.message ?? "").trim();
    const type = String(body?.type ?? "general").trim();
    const bookingId = body?.booking_id !== undefined && body?.booking_id !== null
      ? String(body.booking_id)
      : "";

    const targetIds: string[] = [];
    if (Array.isArray(body?.user_ids)) {
      for (const uid of body.user_ids) {
        if (uid) targetIds.push(String(uid));
      }
    } else if (body?.user_id) {
      targetIds.push(String(body.user_id));
    }

    if (targetIds.length === 0) {
      return jsonResponse({ success: false, error: "Missing user_id or user_ids" }, 400);
    }

    const firebaseConfig = loadFirebaseConfig();
    if (!firebaseConfig) {
      return jsonResponse(
        {
          success: false,
          error:
            "Firebase FCM service account not configured (set FIREBASE_SERVICE_ACCOUNT_JSON or FIREBASE_PROJECT_ID / FIREBASE_CLIENT_EMAIL / FIREBASE_PRIVATE_KEY).",
        },
        503,
      );
    }

    const { data: profiles, error: profileErr } = await supabase
      .from("profiles")
      .select("id, fcm_token")
      .in("id", targetIds);

    if (profileErr) {
      return jsonResponse({ success: false, error: profileErr.message }, 500);
    }

    const recipients = (profiles ?? []).filter(
      (p) => typeof p.fcm_token === "string" && p.fcm_token.trim().length > 0,
    );

    if (recipients.length === 0) {
      return jsonResponse({
        success: true,
        sent: 0,
        skipped: "no_fcm_tokens",
      });
    }

    const accessToken = await getFirebaseAccessToken(firebaseConfig);
    const channelId = URGENT_TYPES.has(type)
      ? "booking_requests_channel"
      : "general_notifications_channel";

    const dataPayload: Record<string, string> = {
      type,
      title,
      body: messageBody,
      ...(bookingId ? { booking_id: bookingId } : {}),
      click_action: "FLUTTER_NOTIFICATION_CLICK",
    };

    if (body?.data && typeof body.data === "object") {
      for (const [k, v] of Object.entries(body.data)) {
        if (v !== null && v !== undefined) {
          dataPayload[String(k)] = String(v);
        }
      }
    }

    let sentCount = 0;
    const staleUserIds: string[] = [];
    const errors: Array<Record<string, unknown>> = [];

    for (const recipient of recipients) {
      const fcmRes = await fetch(
        `https://fcm.googleapis.com/v1/projects/${firebaseConfig.projectId}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: recipient.fcm_token,
              notification: {
                title,
                body: messageBody,
              },
              data: dataPayload,
              android: {
                priority: "high",
                notification: {
                  channel_id: channelId,
                  sound: "default",
                },
              },
              apns: {
                payload: {
                  aps: {
                    sound: "default",
                    "content-available": 1,
                  },
                },
              },
            },
          }),
        },
      );

      if (fcmRes.ok) {
        sentCount++;
      } else {
        const errPayload = await fcmRes.json().catch(() => ({}));
        const errCode =
          errPayload?.error?.details?.[0]?.errorCode ??
          errPayload?.error?.status ??
          "";
        if (errCode === "UNREGISTERED" || errCode === "NOT_FOUND") {
          staleUserIds.push(recipient.id);
        }
        errors.push({ user_id: recipient.id, status: fcmRes.status, error: errPayload });
      }
    }

    if (staleUserIds.length > 0) {
      await supabase
        .from("profiles")
        .update({ fcm_token: null })
        .in("id", staleUserIds);
    }

    return jsonResponse({
      success: true,
      sent: sentCount,
      failed: errors.length,
      cleared_stale_tokens: staleUserIds.length,
    });
  } catch (e) {
    return jsonResponse({ success: false, error: `Server error: ${e}` }, 500);
  }
});
