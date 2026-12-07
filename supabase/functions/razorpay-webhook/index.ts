import { serve } from "https://deno.land/std@0.131.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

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

serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }

  try {
    const webhookSecret = Deno.env.get("RAZORPAY_WEBHOOK_SECRET")?.trim();
    if (!webhookSecret) {
      return new Response("Webhook secret not configured", { status: 500 });
    }

    const signature = req.headers.get("x-razorpay-signature") ?? "";
    const rawBody = await req.text();

    const expected = await generateHmacSha256Hex(rawBody, webhookSecret);
    if (!signature || !timingSafeEqualHex(expected, signature)) {
      return new Response("Invalid webhook signature", { status: 401 });
    }

    const event = JSON.parse(rawBody);
    const eventType = event?.event;

    if (eventType !== "payment.captured" && eventType !== "order.paid") {
      return new Response(JSON.stringify({ received: true, ignored: eventType }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    const paymentEntity = event?.payload?.payment?.entity;
    const orderEntity = event?.payload?.order?.entity;
    const paymentId: string | undefined = paymentEntity?.id;
    const orderId: string | undefined = paymentEntity?.order_id ?? orderEntity?.id;
    const amountPaise = Number(paymentEntity?.amount ?? orderEntity?.amount ?? 0);
    const notes = (paymentEntity?.notes && Object.keys(paymentEntity.notes).length > 0)
      ? paymentEntity.notes
      : (orderEntity?.notes ?? {});

    const idempotencyKey = notes?.idempotency_key;
    const userId = notes?.user_id;
    const salonId = notes?.salon_id ? Number(notes.salon_id) : null;
    const serviceName = notes?.service_name;
    const bookingDate = notes?.booking_date;
    const endTime = notes?.end_time;
    const staffId = notes?.staff_id ? Number(notes.staff_id) : null;

<<<<<<< HEAD
    const platformBookingCharge = notes?.platform_booking_charge
      ? Number(notes.platform_booking_charge)
      : amountPaise / 100;
    const serviceAmount = notes?.service_amount ? Number(notes.service_amount) : null;
    const couponDiscount = notes?.coupon_discount ? Number(notes.coupon_discount) : 0;
    const amountPayableToSalon = notes?.amount_payable_to_salon
      ? Number(notes.amount_payable_to_salon)
      : (serviceAmount !== null ? Math.max(0, serviceAmount - couponDiscount) : 0);
    const totalBookingAmount = notes?.total_booking_amount
      ? Number(notes.total_booking_amount)
      : amountPayableToSalon + platformBookingCharge;
    const platformChargeCity = notes?.platform_charge_city ?? null;
    const platformChargeConfigId = notes?.platform_charge_config_id
      ? Number(notes.platform_charge_config_id)
      : null;

=======
>>>>>>> ae3954f (Save local Trimso changes)
    if (!paymentId || !idempotencyKey || !userId || !salonId || !serviceName || !bookingDate || !endTime) {
      return new Response(JSON.stringify({ received: true, skipped: "missing_booking_notes" }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    const { error: bookingErr } = await supabase.rpc("create_booking_safe", {
      p_idempotency_key: idempotencyKey,
      p_user_id: userId,
      p_salon_id: salonId,
      p_service_name: serviceName,
<<<<<<< HEAD
      p_price: amountPayableToSalon,
=======
      p_price: amountPaise / 100,
>>>>>>> ae3954f (Save local Trimso changes)
      p_booking_date: bookingDate,
      p_end_time: endTime,
      p_payment_id: paymentId,
      p_payment_status: "paid",
      p_staff_id: staffId,
<<<<<<< HEAD
      p_service_amount: serviceAmount,
      p_coupon_discount: couponDiscount,
      p_amount_payable_to_salon: amountPayableToSalon,
      p_platform_booking_charge: platformBookingCharge,
      p_total_booking_amount: totalBookingAmount,
      p_platform_charge_city: platformChargeCity,
      p_platform_charge_config_id: platformChargeConfigId,
=======
>>>>>>> ae3954f (Save local Trimso changes)
    });

    if (bookingErr) {
      const msg = bookingErr.message || "";
      const isConflict = msg.includes("SLOT_CONFLICT") || bookingErr.code === "23P01";
      const keyId = Deno.env.get("RAZORPAY_KEY_ID")?.trim();
      const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET")?.trim();

      if (isConflict && keyId && keySecret && amountPaise >= 100) {
        const auth = `Basic ${btoa(`${keyId}:${keySecret}`)}`;
        await fetch(`https://api.razorpay.com/v1/payments/${paymentId}/refund`, {
          method: "POST",
          headers: {
            Authorization: auth,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            amount: amountPaise,
            notes: { reason: "webhook_slot_conflict_auto_refund", order_id: orderId ?? "" },
          }),
        });
      }
    }

    return new Response(JSON.stringify({ received: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
