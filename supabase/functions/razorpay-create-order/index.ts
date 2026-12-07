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

function isOfferValid(shop: Record<string, unknown>): boolean {
  if (shop.offer_is_active !== true) return false;
  if (shop.offer_valid_until) {
    const expiry = new Date(String(shop.offer_valid_until));
    if (!Number.isNaN(expiry.getTime()) && expiry.getTime() < Date.now()) {
      return false;
    }
  }
  return true;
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

    const payload = await req.json();
    const {
      amount: rawAmount,
      currency = "INR",
      receipt,
      salon_id,
      service_ids,
      coupon_code,
      notes,
    } = payload ?? {};

    if (!salon_id) {
      return jsonResponse(
        { success: false, error: "salon_id is required to determine platform booking charge." },
        400,
      );
    }

    let serviceAmount = 0;
    let effectiveDiscount = 0;
    let amountPayableToSalon = 0;

    // Recompute authoritative service amount & coupon discount from DB
    if (Array.isArray(service_ids) && service_ids.length > 0) {
      const { data: servicesData, error: servicesErr } = await supabase
        .from("services")
        .select("id, price")
        .eq("salon_id", salon_id)
        .in("id", service_ids);

      if (servicesErr || !servicesData || servicesData.length === 0) {
        return jsonResponse(
          { success: false, error: "Selected services could not be verified." },
          400,
        );
      }

      if (servicesData.length !== service_ids.length) {
        return jsonResponse(
          { success: false, error: "One or more selected services are invalid for this salon." },
          400,
        );
      }

      serviceAmount = servicesData.reduce(
        (sum, s) => sum + Number(s.price ?? 0),
        0,
      );

      let discount = 0;
      if (coupon_code && typeof coupon_code === "string" && coupon_code.trim() !== "") {
        const normalizedCode = coupon_code.trim().toUpperCase();
        const { data: shopData } = await supabase
          .from("barber_shops")
          .select("offer_is_active, offer_coupon_code, offer_percentage, offer_min_amount, offer_valid_until")
          .eq("id", salon_id)
          .maybeSingle();

        if (
          shopData &&
          isOfferValid(shopData) &&
          String(shopData.offer_coupon_code ?? "").trim().toUpperCase() === normalizedCode
        ) {
          const minAmount = Number(shopData.offer_min_amount ?? 0);
          if (serviceAmount >= minAmount) {
            const pct = Number(shopData.offer_percentage ?? 0);
            discount = serviceAmount * (pct / 100);
          }
        }
      }

      effectiveDiscount = Math.min(discount, serviceAmount);
      amountPayableToSalon = Math.max(0, Number((serviceAmount - effectiveDiscount).toFixed(2)));
    }

    // Resolve authoritative city-wise (or default) platform booking charge
    const { data: chargeData, error: chargeErr } = await supabase.rpc(
      "get_platform_booking_charge",
      { p_salon_id: Number(salon_id) },
    );

    if (chargeErr) {
      return jsonResponse(
        { success: false, error: `Unable to resolve platform booking charge: ${chargeErr.message}` },
        500,
      );
    }

    const platformBookingCharge = Number(
      chargeData?.booking_charge ?? (typeof rawAmount === "number" ? rawAmount / 100 : 15),
    );
    const platformChargeCity = chargeData?.city_name ? String(chargeData.city_name) : null;
    const platformChargeConfigId = chargeData?.config_id ?? null;
    const totalBookingAmount = Number((amountPayableToSalon + platformBookingCharge).toFixed(2));

    // Platform collects ONLY the platform booking charge via Razorpay
    const authoritativeAmountPaise = Math.round(platformBookingCharge * 100);

    if (authoritativeAmountPaise === 0) {
      return jsonResponse({
        success: true,
        free_booking: true,
        order_id: "",
        amount: 0,
        currency,
        service_amount: serviceAmount,
        coupon_discount: effectiveDiscount,
        amount_payable_to_salon: amountPayableToSalon,
        platform_booking_charge: platformBookingCharge,
        total_booking_amount: totalBookingAmount,
        platform_charge_city: platformChargeCity,
        platform_charge_config_id: platformChargeConfigId,
      });
    }

    if (!Number.isInteger(authoritativeAmountPaise) || authoritativeAmountPaise < 100) {
      return jsonResponse(
        { success: false, error: "Invalid platform charge. Minimum online payment is 100 paise (₹1)." },
        400,
      );
    }

    // Razorpay limits receipt length to 40 characters
    const safeReceipt = String(receipt || `rcpt_${Date.now()}`).slice(0, 40);

    // Razorpay allows up to 15 notes entries (<= 255 chars each).
    // Prioritize booking identifiers + authoritative financial snapshot.
    const sanitizedNotes: Record<string, string> = {
      user_id: user.id,
      service_amount: serviceAmount.toFixed(2),
      coupon_discount: effectiveDiscount.toFixed(2),
      amount_payable_to_salon: amountPayableToSalon.toFixed(2),
      platform_booking_charge: platformBookingCharge.toFixed(2),
      total_booking_amount: totalBookingAmount.toFixed(2),
    };
    if (platformChargeCity) sanitizedNotes.platform_charge_city = platformChargeCity.slice(0, 255);
    if (platformChargeConfigId !== null && platformChargeConfigId !== undefined) {
      sanitizedNotes.platform_charge_config_id = String(platformChargeConfigId);
    }

    if (notes && typeof notes === "object") {
      const priorityKeys = [
        "idempotency_key",
        "salon_id",
        "service_name",
        "booking_date",
        "end_time",
        "staff_id",
      ];
      for (const k of priorityKeys) {
        const v = (notes as Record<string, unknown>)[k];
        if (v !== null && v !== undefined && Object.keys(sanitizedNotes).length < 15) {
          sanitizedNotes[k] = String(v).slice(0, 255);
        }
      }
      for (const [k, v] of Object.entries(notes)) {
        if (Object.keys(sanitizedNotes).length >= 15) break;
        const key = String(k).slice(0, 64);
        if (!(key in sanitizedNotes) && v !== null && v !== undefined) {
          sanitizedNotes[key] = String(v).slice(0, 255);
        }
      }
    }

    const authHeaderRzp = `Basic ${btoa(`${keyId}:${keySecret}`)}`;
    const razorpayRes = await fetch("https://api.razorpay.com/v1/orders", {
      method: "POST",
      headers: {
        Authorization: authHeaderRzp,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        amount: authoritativeAmountPaise,
        currency,
        receipt: safeReceipt,
        payment_capture: 1,
        notes: sanitizedNotes,
      }),
    });

    const razorpayData = await razorpayRes.json();

    if (!razorpayRes.ok) {
      return jsonResponse(
        {
          success: false,
          error: razorpayData.error?.description || "Razorpay order creation failed",
        },
        razorpayRes.status,
      );
    }

    return jsonResponse({
      success: true,
      free_booking: false,
      order_id: razorpayData.id,
      amount: razorpayData.amount,
      currency: razorpayData.currency,
      receipt: razorpayData.receipt,
      service_amount: serviceAmount,
      coupon_discount: effectiveDiscount,
      amount_payable_to_salon: amountPayableToSalon,
      platform_booking_charge: platformBookingCharge,
      total_booking_amount: totalBookingAmount,
      platform_charge_city: platformChargeCity,
      platform_charge_config_id: platformChargeConfigId,
    });
  } catch (e) {
    return jsonResponse({ success: false, error: `Server error: ${e}` }, 500);
  }
});
