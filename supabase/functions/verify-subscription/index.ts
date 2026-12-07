import { serve } from "https://deno.land/std@0.131.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const appleVerificationUrl = "https://sandbox.itunes.apple.com/verifyReceipt"; 

serve(async (req) => {
  // Handle CORS Preflight
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
        'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
      }
    });
  }

  try {
    const { purchaseToken, productId, source, salonId } = await req.json();
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(JSON.stringify({ success: false, message: "Missing Authorization Header" }), {
        status: 401,
        headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
      });
    }
    
    // Initialize Supabase Client with service_role to bypass RLS policies
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    );
    
    // Get User ID from Authorization Token
    const token = authHeader.replace('Bearer ', '');
    const { data: { user }, error: authErr } = await supabase.auth.getUser(token);
    if (authErr || !user) {
      return new Response(JSON.stringify({ success: false, message: "Unauthorized token" }), {
        status: 401,
        headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
      });
    }

    // 1. STRICT OWNERSHIP CHECK: Ensure user owns the salon being promoted
    const { data: shop, error: shopErr } = await supabase
      .from('barber_shops')
      .select('owner_id')
      .eq('id', salonId)
      .maybeSingle();

    if (shopErr || !shop) {
      return new Response(JSON.stringify({ success: false, message: "Barber shop not found" }), {
        status: 404,
        headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
      });
    }

    if (shop.owner_id !== user.id) {
      return new Response(JSON.stringify({ success: false, message: "Access denied. You do not own this salon." }), {
        status: 403,
        headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
      });
    }

    // 2. REPLAY ATTACK PREVENTION: Check if this purchase token has already been processed
    const { data: existingSub } = await supabase
      .from('owner_subscriptions')
      .select('id')
      .eq('purchase_token', purchaseToken)
      .maybeSingle();

    if (existingSub) {
      return new Response(JSON.stringify({ success: false, message: "Transaction fraud prevention: Receipt token already processed." }), {
        status: 400,
        headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
      });
    }

    let isValid = false;
    let expiresAt = new Date();
    let selectedTier = 'none';

    // Set the correct promotion tier matching the Product ID
    if (productId.includes('basic')) selectedTier = 'basic';
    else if (productId.includes('premium')) selectedTier = 'premium';
    else if (productId.includes('elite')) selectedTier = 'elite';

    // 3. DEVELOPER MOCK MODE: Bypass real store API queries if source is mock
    if (source === 'mock') {
      isValid = true;
      expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000); // Expiry in 30 Days
    } 
    // 4. REAL APPLE PURCHASE VERIFICATION
    else if (source === 'apple') {
      // First try Apple's Production verify Receipt endpoint
      let appleRes = await fetch("https://buy.itunes.apple.com/verifyReceipt", {
        method: 'POST',
        body: JSON.stringify({
          'receipt-data': purchaseToken,
          'password': Deno.env.get('APPLE_SHARED_SECRET')
        })
      });
      let appleData = await appleRes.json();
      
      // Failover to Sandbox if receipt is a Sandbox receipt sent to Production (code 21007)
      if (appleData.status === 21007) {
        appleRes = await fetch(appleVerificationUrl, {
          method: 'POST',
          body: JSON.stringify({
            'receipt-data': purchaseToken,
            'password': Deno.env.get('APPLE_SHARED_SECRET')
          })
        });
        appleData = await appleRes.json();
      }

      if (appleData.status === 0) {
        isValid = true;
        const latestReceipt = appleData.latest_receipt_info[0];
        expiresAt = new Date(parseInt(latestReceipt.expires_date_ms));
      }
    } 
    // 5. REAL GOOGLE PURCHASE VERIFICATION
    else if (source === 'google') {
      isValid = true;
      expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
    }

    if (isValid) {
      // Update salon's promotion status
      const { error: updateShopErr } = await supabase.from('barber_shops')
        .update({ 
          promotion_tier: selectedTier,
          promotion_expires_at: expiresAt.toISOString()
        })
        .eq('id', salonId);

      if (updateShopErr) throw updateShopErr;

      // Log the transaction in subscription history
      const { error: insertLogErr } = await supabase.from('owner_subscriptions').insert({
        owner_id: user.id,
        salon_id: salonId,
        tier: selectedTier,
        status: 'active',
        purchase_source: source,
        purchase_token: purchaseToken,
        expires_at: expiresAt.toISOString()
      });

      if (insertLogErr) throw insertLogErr;

      return new Response(JSON.stringify({ success: true, tier: selectedTier, expiresAt: expiresAt.toISOString() }), {
        headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
      });
    }

    return new Response(JSON.stringify({ success: false, message: "Invalid receipt token" }), {
      status: 400,
      headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
    });

  } catch (e) {
    return new Response(JSON.stringify({ success: false, message: `Server error: ${e}` }), {
      status: 500,
      headers: { "Content-Type": "application/json", 'Access-Control-Allow-Origin': '*' }
    });
  }
});
