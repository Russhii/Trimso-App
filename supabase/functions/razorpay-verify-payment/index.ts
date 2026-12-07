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

async function generateHmacSha256Hex(data: string, secret: string): Promise<string> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signatureBuffer = await crypto.subtle.sign("HMAC", key, encoder.encode(data));
  const hashArray = Array.from(new Uint8Array(signatureBuffer));
  return hashArray.map((b) => b.toString(16).padStart(2, "0")).join("");
}

function timingSafeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let result = 0;
  for (let i = 0; i < a.length; i++) {
    result |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return result === 0;
}

async function triggerAutoRefund(
  paymentId: string,
  amountPaise: number,
  keyId: string,
  keySecret: string,
): Promise<boolean> {
  try {
    const auth = `Basic ${btoa(`${keyId}:${keySecret}`)}`;
    const res = await fetch(`https://api.razorpay.com/v1/payments/${paymentId}/refund`, {
      method: "POST",
      headers: {
        Authorization: auth,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        amount: amountPaise,
        notes: { reason: "slot_conflict_auto_refund" },
      }),
    });
    return res.ok;
  } catch (_) {
    return false;
  }
}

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
      return jsonResponse({ success: false, error: "Unauthorized user token" }, 401);
    }

    const keyId = Deno.env.get("RAZORPAY_KEY_ID")?.trim();
    const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET")?.trim();

    if (!keyId || !keySecret) {
      return jsonResponse(
        { success: false, error: "Razorpay credentials missing from server secrets." },
        500,
      );
    }

    const {
      razorpay_order_id,
      razorpay_payment_id,
      razorpay_signature,
      idempotency_key,
      salon_id,
      service_name,
<<<<<<< HEAD
      price,
      service_amount,
      coupon_discount,
      amount_payable_to_salon,
      platform_booking_charge,
      total_booking_amount,
      platform_charge_city,
      platform_charge_config_id,
=======
>>>>>>> ae3954f (Save local Trimso changes)
      booking_date,
      end_time,
      staff_id,
    } = await req.json();

    // Require ALL three Razorpay fields — never skip signature verification
    if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature) {
      return jsonResponse(
        {
          success: false,
          error: "Missing razorpay_order_id, razorpay_payment_id, or razorpay_signature.",
        },
        400,
      );
    }

    const generatedSignature = await generateHmacSha256Hex(
      `${razorpay_order_id}|${razorpay_payment_id}`,
      keySecret,
    );

    if (!timingSafeEqualHex(generatedSignature, String(razorpay_signature))) {
      return jsonResponse(
        { success: false, error: "Signature mismatch. Payment verification failed." },
        400,
      );
    }

<<<<<<< HEAD
    // Fetch authoritative order details from Razorpay to verify paid platform charge
=======
    // Fetch authoritative order details from Razorpay to verify paid amount & ownership
>>>>>>> ae3954f (Save local Trimso changes)
    const rzpAuth = `Basic ${btoa(`${keyId}:${keySecret}`)}`;
    const orderRes = await fetch(`https://api.razorpay.com/v1/orders/${razorpay_order_id}`, {
      headers: { Authorization: rzpAuth },
    });

    if (!orderRes.ok) {
      return jsonResponse(
        { success: false, error: "Unable to verify order with Razorpay." },
        502,
      );
    }

    const orderData = await orderRes.json();
    const paidAmountPaise = Number(orderData.amount ?? 0);
    if (!Number.isFinite(paidAmountPaise) || paidAmountPaise < 100) {
      return jsonResponse(
        { success: false, error: "Invalid order amount reported by Razorpay." },
        400,
      );
    }

<<<<<<< HEAD
    // Authoritative platform charge collected online
    const verifiedPlatformCharge = paidAmountPaise / 100;
    const orderNotes = orderData.notes ?? {};

    const resolvedServiceAmount = Number(
      orderNotes.service_amount ?? service_amount ?? 0,
    );
    const resolvedCouponDiscount = Number(
      orderNotes.coupon_discount ?? coupon_discount ?? 0,
    );
    const resolvedSalonPayable = Number(
      orderNotes.amount_payable_to_salon ??
        amount_payable_to_salon ??
        price ??
        Math.max(0, resolvedServiceAmount - resolvedCouponDiscount),
    );
    const resolvedPlatformCharge = Number(
      orderNotes.platform_booking_charge ?? platform_booking_charge ?? verifiedPlatformCharge,
    );
    const resolvedTotalAmount = Number(
      orderNotes.total_booking_amount ??
        total_booking_amount ??
        (resolvedSalonPayable + resolvedPlatformCharge),
    );
    const resolvedCity = orderNotes.platform_charge_city ?? platform_charge_city ?? null;
    const rawConfigId = orderNotes.platform_charge_config_id ?? platform_charge_config_id;
    const resolvedConfigId = rawConfigId !== undefined && rawConfigId !== null && rawConfigId !== ""
      ? Number(rawConfigId)
      : null;
=======
    const verifiedPriceRupees = paidAmountPaise / 100;
>>>>>>> ae3954f (Save local Trimso changes)

    const { data: bookingResult, error: bookingErr } = await supabase.rpc(
      "create_booking_safe",
      {
        p_idempotency_key: idempotency_key || `rzp_${razorpay_order_id}`,
        p_user_id: user.id,
        p_salon_id: salon_id,
        p_service_name: service_name,
<<<<<<< HEAD
        p_price: resolvedSalonPayable,
=======
        p_price: verifiedPriceRupees,
>>>>>>> ae3954f (Save local Trimso changes)
        p_booking_date: booking_date,
        p_end_time: end_time,
        p_payment_id: razorpay_payment_id,
        p_payment_status: "paid",
        p_staff_id: staff_id || null,
<<<<<<< HEAD
        p_service_amount: resolvedServiceAmount,
        p_coupon_discount: resolvedCouponDiscount,
        p_amount_payable_to_salon: resolvedSalonPayable,
        p_platform_booking_charge: resolvedPlatformCharge,
        p_total_booking_amount: resolvedTotalAmount,
        p_platform_charge_city: resolvedCity,
        p_platform_charge_config_id: resolvedConfigId,
=======
>>>>>>> ae3954f (Save local Trimso changes)
      },
    );

    if (bookingErr) {
      const msg = bookingErr.message || "";
      const isConflict = msg.includes("SLOT_CONFLICT") || bookingErr.code === "23P01";

      if (isConflict) {
        const refunded = await triggerAutoRefund(
          razorpay_payment_id,
          paidAmountPaise,
          keyId,
          keySecret,
        );
        return jsonResponse(
          {
            success: false,
            slot_conflict: true,
            refunded,
            error: refunded
              ? "This slot was just booked by someone else. Your payment has been automatically refunded."
              : `This slot was just booked by someone else. Please contact support with Payment ID ${razorpay_payment_id} for a refund.`,
          },
          409,
        );
      }

      return jsonResponse(
        { success: false, error: `Database error: ${msg}` },
        500,
      );
    }

    const bookingId = bookingResult?.booking_id;

    return jsonResponse({
      success: true,
      booking_id: bookingId,
      payment_id: razorpay_payment_id,
      payment_status: "paid",
    });
  } catch (e) {
    return jsonResponse({ success: false, error: `Server error: ${e}` }, 500);
  }
});
