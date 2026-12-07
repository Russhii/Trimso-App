-- ====================================================================
-- CITY-WISE PLATFORM BOOKING CHARGES & REVENUE SEPARATION MIGRATION
-- Run this in your Supabase SQL Editor (https://supabase.com/dashboard)
-- ====================================================================

-- 1. Cities master table (normalized city reference)
CREATE TABLE IF NOT EXISTS cities (
  id BIGSERIAL PRIMARY KEY,
  name TEXT NOT NULL,
  normalized_name TEXT NOT NULL UNIQUE,
  state TEXT,
  country TEXT DEFAULT 'India',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT TIMEZONE('utc'::text, NOW()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT TIMEZONE('utc'::text, NOW())
);

CREATE INDEX IF NOT EXISTS idx_cities_normalized_name ON cities (normalized_name);

-- 2. Platform settings table (stores global default booking charge)
CREATE TABLE IF NOT EXISTS platform_settings (
  id BIGSERIAL PRIMARY KEY,
  default_booking_charge NUMERIC(10, 2) NOT NULL DEFAULT 15.00 CHECK (default_booking_charge >= 0),
  currency TEXT NOT NULL DEFAULT 'INR',
  created_at TIMESTAMPTZ NOT NULL DEFAULT TIMEZONE('utc'::text, NOW()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT TIMEZONE('utc'::text, NOW())
);

-- Seed default platform_settings row if none exists
INSERT INTO platform_settings (default_booking_charge, currency)
SELECT 15.00, 'INR'
WHERE NOT EXISTS (SELECT 1 FROM platform_settings);

-- 3. City-specific platform booking charges
CREATE TABLE IF NOT EXISTS city_platform_charges (
  id BIGSERIAL PRIMARY KEY,
  city_id BIGINT NOT NULL REFERENCES cities(id) ON DELETE CASCADE,
  booking_charge NUMERIC(10, 2) NOT NULL CHECK (booking_charge >= 0),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT TIMEZONE('utc'::text, NOW()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT TIMEZONE('utc'::text, NOW()),
  CONSTRAINT uq_city_platform_charges_city_id UNIQUE (city_id)
);

-- Seed common Indian cities (does not force city-specific charges; they fall back to default until configured)
INSERT INTO cities (name, normalized_name, state, country, is_active)
VALUES
  ('Pune', 'pune', 'Maharashtra', 'India', TRUE),
  ('Mumbai', 'mumbai', 'Maharashtra', 'India', TRUE),
  ('Nashik', 'nashik', 'Maharashtra', 'India', TRUE),
  ('Delhi', 'delhi', 'Delhi', 'India', TRUE),
  ('Bengaluru', 'bengaluru', 'Karnataka', 'India', TRUE),
  ('Hyderabad', 'hyderabad', 'Telangana', 'India', TRUE),
  ('Chennai', 'chennai', 'Tamil Nadu', 'India', TRUE),
  ('Kolkata', 'kolkata', 'West Bengal', 'India', TRUE),
  ('Ahmedabad', 'ahmedabad', 'Gujarat', 'India', TRUE),
  ('Nagpur', 'nagpur', 'Maharashtra', 'India', TRUE),
  ('Thane', 'thane', 'Maharashtra', 'India', TRUE),
  ('Surat', 'surat', 'Gujarat', 'India', TRUE),
  ('Jaipur', 'jaipur', 'Rajasthan', 'India', TRUE)
ON CONFLICT (normalized_name) DO NOTHING;

-- 4. Reference normalized city on barber_shops
ALTER TABLE barber_shops
  ADD COLUMN IF NOT EXISTS city_id BIGINT REFERENCES cities(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_barber_shops_city_id ON barber_shops (city_id);

-- Backfill existing barber_shops.city_id from address where a known city name appears
UPDATE barber_shops bs
SET city_id = c.id
FROM cities c
WHERE bs.city_id IS NULL
  AND bs.address IS NOT NULL
  AND LOWER(bs.address) ~ ('\m' || c.normalized_name || '\M');

-- 5. Add financial snapshot columns on bookings
ALTER TABLE bookings
  ADD COLUMN IF NOT EXISTS service_amount NUMERIC(10, 2),
  ADD COLUMN IF NOT EXISTS coupon_discount NUMERIC(10, 2) DEFAULT 0,
  ADD COLUMN IF NOT EXISTS amount_payable_to_salon NUMERIC(10, 2),
  ADD COLUMN IF NOT EXISTS platform_booking_charge NUMERIC(10, 2),
  ADD COLUMN IF NOT EXISTS total_booking_amount NUMERIC(10, 2),
  ADD COLUMN IF NOT EXISTS platform_charge_city TEXT,
  ADD COLUMN IF NOT EXISTS platform_charge_config_id BIGINT REFERENCES city_platform_charges(id) ON DELETE SET NULL;

-- ====================================================================
-- ROW LEVEL SECURITY (RLS)
-- ====================================================================

ALTER TABLE cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE city_platform_charges ENABLE ROW LEVEL SECURITY;

-- Public/authenticated read access
DROP POLICY IF EXISTS "Allow read cities" ON cities;
CREATE POLICY "Allow read cities"
ON cities FOR SELECT
TO authenticated, anon
USING (TRUE);

DROP POLICY IF EXISTS "Allow read platform_settings" ON platform_settings;
CREATE POLICY "Allow read platform_settings"
ON platform_settings FOR SELECT
TO authenticated, anon
USING (TRUE);

DROP POLICY IF EXISTS "Allow read city_platform_charges" ON city_platform_charges;
CREATE POLICY "Allow read city_platform_charges"
ON city_platform_charges FOR SELECT
TO authenticated, anon
USING (TRUE);

-- Admin & service_role write access
DROP POLICY IF EXISTS "Service role full access on cities" ON cities;
CREATE POLICY "Service role full access on cities"
ON cities FOR ALL
TO service_role
USING (TRUE) WITH CHECK (TRUE);

DROP POLICY IF EXISTS "Admin manage cities" ON cities;
CREATE POLICY "Admin manage cities"
ON cities FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM profiles
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM profiles
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
);

DROP POLICY IF EXISTS "Service role full access on platform_settings" ON platform_settings;
CREATE POLICY "Service role full access on platform_settings"
ON platform_settings FOR ALL
TO service_role
USING (TRUE) WITH CHECK (TRUE);

DROP POLICY IF EXISTS "Admin manage platform_settings" ON platform_settings;
CREATE POLICY "Admin manage platform_settings"
ON platform_settings FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM profiles
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM profiles
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
);

DROP POLICY IF EXISTS "Service role full access on city_platform_charges" ON city_platform_charges;
CREATE POLICY "Service role full access on city_platform_charges"
ON city_platform_charges FOR ALL
TO service_role
USING (TRUE) WITH CHECK (TRUE);

DROP POLICY IF EXISTS "Admin manage city_platform_charges" ON city_platform_charges;
CREATE POLICY "Admin manage city_platform_charges"
ON city_platform_charges FOR ALL
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM profiles
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM profiles
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
);

-- ====================================================================
-- CITY NORMALIZATION & PLATFORM CHARGE LOOKUP FUNCTIONS
-- ====================================================================

CREATE OR REPLACE FUNCTION normalize_city_name(p_name TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_clean TEXT;
BEGIN
  IF p_name IS NULL THEN
    RETURN '';
  END IF;

  v_clean := LOWER(TRIM(p_name));
  -- Strip common comma-separated suffixes like ", Maharashtra"
  v_clean := SPLIT_PART(v_clean, ',', 1);
  -- Strip trailing " city" or " district"
  v_clean := REGEXP_REPLACE(v_clean, '\s+(city|district)$', '', 'i');
  -- Collapse internal whitespace
  v_clean := REGEXP_REPLACE(TRIM(v_clean), '\s+', ' ', 'g');

  RETURN v_clean;
END;
$$;

CREATE OR REPLACE FUNCTION resolve_salon_city(
  p_city_name TEXT,
  p_state TEXT DEFAULT NULL,
  p_country TEXT DEFAULT 'India'
) RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_norm TEXT;
  v_city_id BIGINT;
  v_display_name TEXT;
BEGIN
  v_norm := normalize_city_name(p_city_name);
  IF v_norm = '' THEN
    RETURN NULL;
  END IF;

  SELECT id INTO v_city_id
  FROM cities
  WHERE normalized_name = v_norm
  LIMIT 1;

  IF v_city_id IS NOT NULL THEN
    RETURN v_city_id;
  END IF;

  v_display_name := INITCAP(v_norm);

  INSERT INTO cities (name, normalized_name, state, country, is_active)
  VALUES (v_display_name, v_norm, NULLIF(TRIM(p_state), ''), COALESCE(NULLIF(TRIM(p_country), ''), 'India'), TRUE)
  ON CONFLICT (normalized_name) DO UPDATE
    SET updated_at = NOW()
  RETURNING id INTO v_city_id;

  RETURN v_city_id;
END;
$$;

CREATE OR REPLACE FUNCTION get_platform_booking_charge(p_salon_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
AS $$
DECLARE
  v_default_charge NUMERIC(10, 2) := 15.00;
  v_city_id BIGINT;
  v_city_name TEXT;
  v_config_id BIGINT;
  v_city_charge NUMERIC(10, 2);
BEGIN
  SELECT default_booking_charge INTO v_default_charge
  FROM platform_settings
  ORDER BY id ASC
  LIMIT 1;

  v_default_charge := COALESCE(v_default_charge, 15.00);

  SELECT bs.city_id, c.name
  INTO v_city_id, v_city_name
  FROM barber_shops bs
  LEFT JOIN cities c ON c.id = bs.city_id AND c.is_active = TRUE
  WHERE bs.id = p_salon_id;

  IF v_city_id IS NOT NULL AND v_city_name IS NOT NULL THEN
    SELECT cpc.id, cpc.booking_charge
    INTO v_config_id, v_city_charge
    FROM city_platform_charges cpc
    WHERE cpc.city_id = v_city_id
      AND cpc.is_active = TRUE
    LIMIT 1;
  END IF;

  IF v_config_id IS NOT NULL AND v_city_charge IS NOT NULL THEN
    RETURN jsonb_build_object(
      'booking_charge', v_city_charge,
      'city_id', v_city_id,
      'city_name', v_city_name,
      'config_id', v_config_id,
      'is_city_specific', TRUE
    );
  END IF;

  RETURN jsonb_build_object(
    'booking_charge', v_default_charge,
    'city_id', v_city_id,
    'city_name', v_city_name,
    'config_id', NULL,
    'is_city_specific', FALSE
  );
END;
$$;

-- ====================================================================
-- ADMIN SECURITY DEFINER RPCS FOR PLATFORM CHARGES
-- ====================================================================

CREATE OR REPLACE FUNCTION _assert_is_admin()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM profiles
    WHERE id = auth.uid() AND user_type = 'admin'
  ) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only admin users can modify platform charges.';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION admin_update_default_platform_charge(p_charge NUMERIC)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_id BIGINT;
BEGIN
  PERFORM _assert_is_admin();

  IF p_charge IS NULL OR p_charge < 0 THEN
    RAISE EXCEPTION 'INVALID_CHARGE: Default platform charge must be >= 0.';
  END IF;

  SELECT id INTO v_id FROM platform_settings ORDER BY id ASC LIMIT 1;

  IF v_id IS NULL THEN
    INSERT INTO platform_settings (default_booking_charge, currency)
    VALUES (p_charge, 'INR')
    RETURNING id INTO v_id;
  ELSE
    UPDATE platform_settings
    SET default_booking_charge = p_charge,
        updated_at = NOW()
    WHERE id = v_id;
  END IF;

  RETURN jsonb_build_object('success', TRUE, 'id', v_id, 'default_booking_charge', p_charge);
END;
$$;

CREATE OR REPLACE FUNCTION admin_upsert_city_platform_charge(
  p_city_name TEXT,
  p_state TEXT DEFAULT NULL,
  p_country TEXT DEFAULT 'India',
  p_booking_charge NUMERIC DEFAULT 15.00,
  p_is_active BOOLEAN DEFAULT TRUE
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_city_id BIGINT;
  v_config_id BIGINT;
BEGIN
  PERFORM _assert_is_admin();

  IF p_booking_charge IS NULL OR p_booking_charge < 0 THEN
    RAISE EXCEPTION 'INVALID_CHARGE: Booking charge must be >= 0.';
  END IF;

  v_city_id := resolve_salon_city(p_city_name, p_state, p_country);
  IF v_city_id IS NULL THEN
    RAISE EXCEPTION 'INVALID_CITY: City name is required.';
  END IF;

  INSERT INTO city_platform_charges (city_id, booking_charge, is_active)
  VALUES (v_city_id, p_booking_charge, COALESCE(p_is_active, TRUE))
  ON CONFLICT (city_id) DO UPDATE
    SET booking_charge = EXCLUDED.booking_charge,
        is_active = EXCLUDED.is_active,
        updated_at = NOW()
  RETURNING id INTO v_config_id;

  RETURN jsonb_build_object(
    'success', TRUE,
    'id', v_config_id,
    'city_id', v_city_id,
    'booking_charge', p_booking_charge,
    'is_active', COALESCE(p_is_active, TRUE)
  );
END;
$$;

CREATE OR REPLACE FUNCTION admin_toggle_city_platform_charge(
  p_config_id BIGINT,
  p_is_active BOOLEAN
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  PERFORM _assert_is_admin();

  UPDATE city_platform_charges
  SET is_active = p_is_active,
      updated_at = NOW()
  WHERE id = p_config_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: City platform charge configuration not found.';
  END IF;

  RETURN jsonb_build_object('success', TRUE, 'id', p_config_id, 'is_active', p_is_active);
END;
$$;

CREATE OR REPLACE FUNCTION admin_delete_city_platform_charge(p_config_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  PERFORM _assert_is_admin();

  DELETE FROM city_platform_charges
  WHERE id = p_config_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: City platform charge configuration not found.';
  END IF;

  RETURN jsonb_build_object('success', TRUE, 'id', p_config_id);
END;
$$;

-- ====================================================================
-- UPDATED SAFE BOOKING TRANSACTION PROCEDURE (WITH FINANCIAL SNAPSHOT)
-- ====================================================================

DROP FUNCTION IF EXISTS create_booking_safe(text,uuid,bigint,text,numeric,timestamp with time zone,timestamp with time zone,text,text,bigint);
DROP FUNCTION IF EXISTS create_booking_safe;

CREATE OR REPLACE FUNCTION create_booking_safe(
  p_idempotency_key TEXT,
  p_user_id UUID,
  p_salon_id BIGINT,
  p_service_name TEXT,
  p_price NUMERIC,
  p_booking_date TIMESTAMPTZ,
  p_end_time TIMESTAMPTZ,
  p_payment_id TEXT,
  p_payment_status TEXT,
  p_staff_id BIGINT DEFAULT NULL,
  p_service_amount NUMERIC DEFAULT NULL,
  p_coupon_discount NUMERIC DEFAULT 0,
  p_amount_payable_to_salon NUMERIC DEFAULT NULL,
  p_platform_booking_charge NUMERIC DEFAULT NULL,
  p_total_booking_amount NUMERIC DEFAULT NULL,
  p_platform_charge_city TEXT DEFAULT NULL,
  p_platform_charge_config_id BIGINT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_assigned_staff_id BIGINT := p_staff_id;
  v_booking_id BIGINT;
  v_total_staff INT;
  v_charge_info JSONB;
  v_salon_payable NUMERIC(10, 2);
  v_service_amount NUMERIC(10, 2);
  v_coupon_discount NUMERIC(10, 2);
  v_platform_charge NUMERIC(10, 2);
  v_total_amount NUMERIC(10, 2);
  v_charge_city TEXT;
  v_charge_config_id BIGINT;
BEGIN
  -- 1. Idempotency check
  IF EXISTS (SELECT 1 FROM bookings WHERE idempotency_key = p_idempotency_key) THEN
    SELECT id INTO v_booking_id FROM bookings WHERE idempotency_key = p_idempotency_key;
    RETURN jsonb_build_object('booking_id', v_booking_id, 'status', 'already_exists');
  END IF;

  -- Get total staff count registered for this salon
  SELECT COUNT(*) INTO v_total_staff FROM staff WHERE salon_id = p_salon_id;

  -- 2. Staff Conflict & Auto-Assignment Logic
  IF v_assigned_staff_id IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM bookings
      WHERE salon_id = p_salon_id
        AND staff_id = v_assigned_staff_id
        AND status NOT IN ('cancelled', 'rejected')
        AND booking_date < p_end_time
        AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > p_booking_date
    ) THEN
      RAISE EXCEPTION 'SLOT_CONFLICT: Selected barber is already booked for this time slot.';
    END IF;
  ELSE
    IF v_total_staff > 0 THEN
      SELECT id INTO v_assigned_staff_id
      FROM staff
      WHERE salon_id = p_salon_id
        AND id NOT IN (
          SELECT staff_id FROM bookings
          WHERE salon_id = p_salon_id
            AND staff_id IS NOT NULL
            AND status NOT IN ('cancelled', 'rejected')
            AND booking_date < p_end_time
            AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > p_booking_date
        )
      LIMIT 1;

      IF v_assigned_staff_id IS NULL THEN
        RAISE EXCEPTION 'SLOT_CONFLICT: All barbers are fully booked for this time slot.';
      END IF;
    ELSE
      IF EXISTS (
        SELECT 1 FROM bookings
        WHERE salon_id = p_salon_id
          AND status NOT IN ('cancelled', 'rejected')
          AND booking_date < p_end_time
          AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > p_booking_date
      ) THEN
        RAISE EXCEPTION 'SLOT_CONFLICT: Time slot is fully booked.';
      END IF;
    END IF;
  END IF;

  -- 3. Resolve snapshot financial fields
  v_salon_payable := COALESCE(p_amount_payable_to_salon, p_price, 0);
  v_coupon_discount := COALESCE(p_coupon_discount, 0);
  v_service_amount := COALESCE(p_service_amount, v_salon_payable + v_coupon_discount);

  IF p_platform_booking_charge IS NULL THEN
    v_charge_info := get_platform_booking_charge(p_salon_id);
    v_platform_charge := (v_charge_info->>'booking_charge')::NUMERIC(10, 2);
    v_charge_city := COALESCE(p_platform_charge_city, v_charge_info->>'city_name');
    v_charge_config_id := COALESCE(
      p_platform_charge_config_id,
      NULLIF(v_charge_info->>'config_id', '')::BIGINT
    );
  ELSE
    v_platform_charge := p_platform_booking_charge;
    v_charge_city := p_platform_charge_city;
    v_charge_config_id := p_platform_charge_config_id;
  END IF;

  v_total_amount := COALESCE(p_total_booking_amount, v_salon_payable + v_platform_charge);

  -- 4. Atomic Insertion
  INSERT INTO bookings (
    idempotency_key,
    user_id,
    salon_id,
    service_name,
    price,
    service_amount,
    coupon_discount,
    amount_payable_to_salon,
    platform_booking_charge,
    total_booking_amount,
    platform_charge_city,
    platform_charge_config_id,
    booking_date,
    end_time,
    payment_id,
    payment_status,
    staff_id,
    status,
    created_at
  ) VALUES (
    p_idempotency_key,
    p_user_id,
    p_salon_id,
    p_service_name,
    v_salon_payable,
    v_service_amount,
    v_coupon_discount,
    v_salon_payable,
    v_platform_charge,
    v_total_amount,
    v_charge_city,
    v_charge_config_id,
    p_booking_date,
    p_end_time,
    p_payment_id,
    p_payment_status,
    v_assigned_staff_id,
    'pending',
    NOW()
  ) RETURNING id INTO v_booking_id;

  RETURN jsonb_build_object('booking_id', v_booking_id, 'status', 'created');
END;
$$;
