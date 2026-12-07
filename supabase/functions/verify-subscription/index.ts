import { serve } from "https://deno.land/std@0.131.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const appleProductionUrl = "https://buy.itunes.apple.com/verifyReceipt";
const appleSandboxUrl = "https://sandbox.itunes.apple.com/verifyReceipt";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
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

async function getGooglePlayAccessToken(serviceAccountJson: string): Promise<string> {
  const sa = JSON.parse(serviceAccountJson);
  const nowSec = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/androidpublisher",
      aud: "https://oauth2.googleapis.com/token",
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );

  const unsignedJwt = `${header}.${claimSet}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedJwt),
  );

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsignedJwt}.${base64UrlEncode(new Uint8Array(signature))}`,
    }),
  });
  const tokenData = await tokenRes.json();
  if (!tokenRes.ok || !tokenData.access_token) {
    throw new Error(tokenData.error_description || "Failed to obtain Google Play OAuth token");
  }
  return String(tokenData.access_token);
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const { purchaseToken, productId, source, salonId } = await req.json();
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ success: false, message: "Missing Authorization Header" }, 401);
    }

    if (!purchaseToken || !productId || !source || !salonId) {
      return jsonResponse({ success: false, message: "Missing required purchase fields." }, 400);
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    const token = authHeader.replace("Bearer ", "").trim();
    const { data: { user }, error: authErr } = await supabase.auth.getUser(token);
    if (authErr || !user) {
      return jsonResponse({ success: false, message: "Unauthorized token" }, 401);
    }

    // 1. STRICT OWNERSHIP CHECK: Ensure user owns the salon being promoted
    const { data: shop, error: shopErr } = await supabase
      .from("barber_shops")
      .select("owner_id")
      .eq("id", salonId)
      .maybeSingle();

    if (shopErr || !shop) {
      return jsonResponse({ success: false, message: "Barber shop not found" }, 404);
    }

    if (shop.owner_id !== user.id) {
      return jsonResponse({ success: false, message: "Access denied. You do not own this salon." }, 403);
    }

    // 2. REPLAY ATTACK PREVENTION
    const { data: existingSub } = await supabase
      .from("owner_subscriptions")
      .select("id")
      .eq("purchase_token", purchaseToken)
      .maybeSingle();

    if (existingSub) {
      return jsonResponse(
        { success: false, message: "Transaction fraud prevention: Receipt token already processed." },
        400,
      );
    }

    let isValid = false;
    let expiresAt = new Date();
    let selectedTier = "none";

    if (String(productId).includes("basic")) selectedTier = "basic";
    else if (String(productId).includes("premium")) selectedTier = "premium";
    else if (String(productId).includes("elite")) selectedTier = "elite";

    if (selectedTier === "none") {
      return jsonResponse({ success: false, message: "Unrecognized subscription product ID." }, 400);
    }

    // 3. DEVELOPER MOCK MODE (only when explicitly enabled in secrets)
    if (source === "mock") {
      if (Deno.env.get("ALLOW_MOCK_SUBSCRIPTIONS") !== "true") {
        return jsonResponse(
          { success: false, message: "Mock subscriptions are disabled on the server." },
          403,
        );
      }
      isValid = true;
      expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
    }
    // 4. REAL APPLE PURCHASE VERIFICATION
    else if (source === "apple") {
      const appleSecret = Deno.env.get("APPLE_SHARED_SECRET");
      if (!appleSecret) {
        return jsonResponse({ success: false, message: "Apple verification secret not configured." }, 503);
      }

      let appleRes = await fetch(appleProductionUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          "receipt-data": purchaseToken,
          password: appleSecret,
        }),
      });
      let appleData = await appleRes.json();

      if (appleData.status === 21007) {
        appleRes = await fetch(appleSandboxUrl, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            "receipt-data": purchaseToken,
            password: appleSecret,
          }),
        });
        appleData = await appleRes.json();
      }

      if (appleData.status === 0 && Array.isArray(appleData.latest_receipt_info) && appleData.latest_receipt_info.length > 0) {
        const latestReceipt = appleData.latest_receipt_info[0];
        const expMs = parseInt(latestReceipt.expires_date_ms, 10);
        if (Number.isFinite(expMs) && expMs > Date.now()) {
          isValid = true;
          expiresAt = new Date(expMs);
        }
      }
    }
    // 5. REAL GOOGLE PLAY PURCHASE VERIFICATION
    else if (source === "google") {
      const playSaJson = Deno.env.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON")?.trim();
      const packageName = Deno.env.get("GOOGLE_PLAY_PACKAGE_NAME")?.trim() || "com.app.trimso";

      if (!playSaJson) {
        return jsonResponse(
          {
            success: false,
            message: "Google Play receipt verification is not configured on the server.",
          },
          503,
        );
      }

      const accessToken = await getGooglePlayAccessToken(playSaJson);
      const verifyUrl =
        `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(packageName)}/purchases/subscriptions/${encodeURIComponent(String(productId))}/tokens/${encodeURIComponent(String(purchaseToken))}`;

      const playRes = await fetch(verifyUrl, {
        headers: { Authorization: `Bearer ${accessToken}` },
      });
      if (playRes.ok) {
        const playData = await playRes.json();
        const expiryMs = parseInt(String(playData.expiryTimeMillis ?? "0"), 10);
        if (Number.isFinite(expiryMs) && expiryMs > Date.now() && playData.cancelReason === undefined) {
          isValid = true;
          expiresAt = new Date(expiryMs);
        }
      }
    } else {
      return jsonResponse({ success: false, message: "Unsupported purchase source." }, 400);
    }

    if (isValid) {
      const { error: updateShopErr } = await supabase
        .from("barber_shops")
        .update({
          promotion_tier: selectedTier,
          promotion_expires_at: expiresAt.toISOString(),
        })
        .eq("id", salonId);

      if (updateShopErr) throw updateShopErr;

      const { error: insertLogErr } = await supabase.from("owner_subscriptions").insert({
        owner_id: user.id,
        salon_id: salonId,
        tier: selectedTier,
        status: "active",
        purchase_source: source,
        purchase_token: purchaseToken,
        expires_at: expiresAt.toISOString(),
      });

      if (insertLogErr) throw insertLogErr;

      return jsonResponse({
        success: true,
        tier: selectedTier,
        expiresAt: expiresAt.toISOString(),
      });
    }

    return jsonResponse({ success: false, message: "Invalid or expired receipt token" }, 400);
  } catch (e) {
    return jsonResponse({ success: false, message: `Server error: ${e}` }, 500);
  }
});
