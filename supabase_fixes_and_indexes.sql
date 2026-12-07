-- ====================================================================
-- TRIMSO PERFORMANCE INDEXES, ADMIN RLS & DASHBOARD RPCS MIGRATION
-- Run this idempotent script in your Supabase SQL Editor
-- ====================================================================

-- 1. Account suspension flag on profiles
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS is_suspended BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. Non-recursive SECURITY DEFINER admin helper
CREATE OR REPLACE FUNCTION public.is_admin_user()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND LOWER(COALESCE(user_type, '')) = 'admin'
  );
$$;

-- 3. Admin SELECT & management RLS policies (fixes ₹0 bookings & shop management)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_tables WHERE schemaname = 'public' AND tablename = 'bookings') THEN
    DROP POLICY IF EXISTS "Admin select all bookings" ON public.bookings;
    CREATE POLICY "Admin select all bookings"
      ON public.bookings FOR SELECT TO authenticated
      USING (public.is_admin_user());
  END IF;

  IF EXISTS (SELECT 1 FROM pg_tables WHERE schemaname = 'public' AND tablename = 'profiles') THEN
    DROP POLICY IF EXISTS "Admin select all profiles" ON public.profiles;
    CREATE POLICY "Admin select all profiles"
      ON public.profiles FOR SELECT TO authenticated
      USING (public.is_admin_user());

    DROP POLICY IF EXISTS "Admin update all profiles" ON public.profiles;
    CREATE POLICY "Admin update all profiles"
      ON public.profiles FOR UPDATE TO authenticated
      USING (public.is_admin_user())
      WITH CHECK (public.is_admin_user());
  END IF;

  IF EXISTS (SELECT 1 FROM pg_tables WHERE schemaname = 'public' AND tablename = 'barber_shops') THEN
    DROP POLICY IF EXISTS "Admin manage all barber_shops" ON public.barber_shops;
    CREATE POLICY "Admin manage all barber_shops"
      ON public.barber_shops FOR ALL TO authenticated
      USING (public.is_admin_user())
      WITH CHECK (public.is_admin_user());
  END IF;
END $$;

-- 4. Admin account suspension RPC
DROP FUNCTION IF EXISTS public.admin_set_user_suspension(UUID, BOOLEAN);
CREATE OR REPLACE FUNCTION public.admin_set_user_suspension(
  p_user_id UUID,
  p_suspended BOOLEAN
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin_user() THEN
    RAISE EXCEPTION 'FORBIDDEN: Only administrators can suspend or restore users.';
  END IF;

  IF p_user_id = auth.uid() THEN
    RAISE EXCEPTION 'INVALID_ACTION: Administrators cannot suspend their own account.';
  END IF;

  UPDATE public.profiles
  SET is_suspended = COALESCE(p_suspended, FALSE),
      updated_at = NOW()
  WHERE id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: User profile not found.';
  END IF;

  RETURN jsonb_build_object(
    'success', TRUE,
    'user_id', p_user_id,
    'is_suspended', COALESCE(p_suspended, FALSE)
  );
END;
$$;

-- 5. Cascade shop deletion RPC (referenced by AdminPage & BarberShopDetails)
DROP FUNCTION IF EXISTS public.delete_shop_cascade(BIGINT);
CREATE OR REPLACE FUNCTION public.delete_shop_cascade(p_shop_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_owner_id UUID;
BEGIN
  SELECT owner_id INTO v_owner_id
  FROM public.barber_shops
  WHERE id = p_shop_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: Barber shop not found.';
  END IF;

  IF NOT public.is_admin_user() AND v_owner_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'FORBIDDEN: Only the salon owner or an admin can delete this shop.';
  END IF;

  BEGIN
    DELETE FROM public.flagged_content
    WHERE review_id IN (SELECT id FROM public.reviews WHERE salon_id = p_shop_id);
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.reviews WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.inbox_messages WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.bookings WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.services WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.staff WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.owner_subscriptions WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.shop_schedules WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  BEGIN
    DELETE FROM public.promotions WHERE salon_id = p_shop_id;
  EXCEPTION WHEN undefined_table OR undefined_column THEN NULL;
  END;

  DELETE FROM public.barber_shops WHERE id = p_shop_id;

  RETURN jsonb_build_object('success', TRUE, 'shop_id', p_shop_id);
END;
$$;

-- 6. Fast aggregated Admin Dashboard statistics RPC (eliminates 6 full-table scans)
DROP FUNCTION IF EXISTS public.admin_get_dashboard_stats();
DROP FUNCTION IF EXISTS public.admin_get_dashboard_stats(TIMESTAMPTZ);
CREATE OR REPLACE FUNCTION public.admin_get_dashboard_stats(
  p_start_date TIMESTAMPTZ DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_total_revenue NUMERIC := 0;
  v_total_bookings BIGINT := 0;
  v_avg_booking NUMERIC := 0;
  v_users_count BIGINT := 0;
  v_salons_count BIGINT := 0;
  v_flagged_count BIGINT := 0;
  v_shop_revenue JSONB := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin_user() THEN
    RAISE EXCEPTION 'FORBIDDEN: Admin access required.';
  END IF;

  SELECT
    COALESCE(SUM(COALESCE(platform_booking_charge, 0)), 0),
    COUNT(*)
  INTO v_total_revenue, v_total_bookings
  FROM public.bookings
  WHERE status NOT IN ('cancelled', 'rejected')
    AND (p_start_date IS NULL OR created_at >= p_start_date);

  IF v_total_bookings > 0 THEN
    v_avg_booking := ROUND((v_total_revenue / v_total_bookings)::NUMERIC, 2);
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj ORDER BY total_rev DESC), '[]'::jsonb)
  INTO v_shop_revenue
  FROM (
    SELECT
      bs.name,
      SUM(COALESCE(b.amount_payable_to_salon, b.price, 0)) AS total_rev,
      jsonb_build_object(
        'name', COALESCE(bs.name, 'Unknown Salon'),
        'total_revenue', SUM(COALESCE(b.amount_payable_to_salon, b.price, 0))
      ) AS row_obj
    FROM public.bookings b
    JOIN public.barber_shops bs ON bs.id = b.salon_id
    WHERE b.status = 'completed'
      AND (p_start_date IS NULL OR b.created_at >= p_start_date)
    GROUP BY bs.id, bs.name
  ) sub;

  SELECT COUNT(*) INTO v_users_count FROM public.profiles;
  SELECT COUNT(*) INTO v_salons_count FROM public.barber_shops;
  SELECT COUNT(*) INTO v_flagged_count FROM public.flagged_content;

  RETURN jsonb_build_object(
    'totalRevenue', v_total_revenue,
    'totalBookings', v_total_bookings,
    'avgBooking', v_avg_booking,
    'shopRevenue', v_shop_revenue,
    'users', v_users_count,
    'salons', v_salons_count,
    'flagged', v_flagged_count
  );
END;
$$;

-- 7. Fast per-shop revenue aggregation RPC (eliminates N+1 AdminPage revenue loop)
DROP FUNCTION IF EXISTS public.admin_get_shop_revenues();
CREATE OR REPLACE FUNCTION public.admin_get_shop_revenues()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result JSONB := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin_user() THEN
    RAISE EXCEPTION 'FORBIDDEN: Admin access required.';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', bs.id,
        'name', COALESCE(bs.name, 'Unnamed Salon'),
        'revenue', COALESCE(rev.total_rev, 0)
      )
      ORDER BY COALESCE(rev.total_rev, 0) DESC
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.barber_shops bs
  LEFT JOIN (
    SELECT
      b.salon_id,
      SUM(
        COALESCE(b.amount_payable_to_salon, b.price, 0) +
        COALESCE((
          SELECT SUM(COALESCE((addon->>'price')::NUMERIC, 0))
          FROM jsonb_array_elements(COALESCE(b.addons, '[]'::jsonb)) AS addon
          WHERE addon->>'status' = 'accepted'
        ), 0)
      ) AS total_rev
    FROM public.bookings b
    WHERE b.status = 'completed'
    GROUP BY b.salon_id
  ) rev ON rev.salon_id = bs.id;

  RETURN v_result;
END;
$$;

-- 8. Composite performance indexes
CREATE INDEX IF NOT EXISTS idx_bookings_salon_date_status
  ON public.bookings (salon_id, booking_date, status);

CREATE INDEX IF NOT EXISTS idx_bookings_user_created
  ON public.bookings (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_bookings_status_created
  ON public.bookings (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_inbox_messages_user_created
  ON public.inbox_messages (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_reviews_salon_created
  ON public.reviews (salon_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_services_salon_id
  ON public.services (salon_id);

CREATE INDEX IF NOT EXISTS idx_staff_salon_id
  ON public.staff (salon_id);

CREATE INDEX IF NOT EXISTS idx_barber_shops_owner_id
  ON public.barber_shops (owner_id);
