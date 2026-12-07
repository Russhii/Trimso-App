-- ====================================================================
-- REVIEW MODERATION & FLAGGING SYSTEM MIGRATION SCRIPT
-- Run this in your Supabase SQL Editor (https://supabase.com/dashboard)
-- ====================================================================

-- 1. Add moderation columns to reviews table
ALTER TABLE reviews 
ADD COLUMN IF NOT EXISTS moderation_status TEXT DEFAULT 'approved', -- 'pending', 'approved', 'flagged'
ADD COLUMN IF NOT EXISTS is_hidden BOOLEAN DEFAULT FALSE;

-- 2. Create the flagged_content table (if it doesn't exist)
CREATE TABLE IF NOT EXISTS flagged_content (
  id BIGSERIAL PRIMARY KEY,
  review_id BIGINT REFERENCES reviews(id) ON DELETE CASCADE,
  reporter_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()) NOT NULL
);

-- 3. Enable Row Level Security (RLS) on flagged_content
ALTER TABLE flagged_content ENABLE ROW LEVEL SECURITY;

-- 4. Create RLS Policies for flagged_content
-- Policy: Allow authenticated users to report reviews
DROP POLICY IF EXISTS "Allow authenticated users to insert reports" ON flagged_content;
CREATE POLICY "Allow authenticated users to insert reports" 
ON flagged_content 
FOR INSERT 
TO authenticated 
WITH CHECK (auth.uid() = reporter_id);

-- Policy: Allow select for owners, reporters, and admins
DROP POLICY IF EXISTS "Allow select for owners, reporters, and admins" ON flagged_content;
CREATE POLICY "Allow select for owners, reporters, and admins" 
ON flagged_content 
FOR SELECT 
TO authenticated 
USING (
  -- 1. User is an Admin
  EXISTS (
    SELECT 1 FROM profiles 
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  ) OR
  -- 2. User is the reporter who submitted the flag
  auth.uid() = reporter_id OR
  -- 3. User owns the salon matching the flagged review
  EXISTS (
    SELECT 1 FROM reviews
    JOIN barber_shops ON reviews.salon_id = barber_shops.id
    WHERE reviews.id = flagged_content.review_id 
      AND barber_shops.owner_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "Allow admins to delete flagged content" ON flagged_content;
CREATE POLICY "Allow admins to delete flagged content" 
ON flagged_content 
FOR DELETE 
TO authenticated 
USING (
  EXISTS (
    SELECT 1 FROM profiles 
    WHERE profiles.id = auth.uid() AND profiles.user_type = 'admin'
  )
);

-- ====================================================================
-- MOBILE SUBSCRIPTION (IAP) PROMOTION SYSTEM SCHEMA
-- ====================================================================

-- 1. Create custom enum type for promotion tiers (safely check first)
DO $$ 
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'promotion_tier_type') THEN
    CREATE TYPE promotion_tier_type AS ENUM ('none', 'basic', 'premium', 'elite');
  END IF;
END $$;

-- 2. Add promotion status columns to barber_shops table
ALTER TABLE barber_shops 
ADD COLUMN IF NOT EXISTS promotion_tier promotion_tier_type DEFAULT 'none',
ADD COLUMN IF NOT EXISTS promotion_expires_at TIMESTAMP WITH TIME ZONE DEFAULT NULL;

-- 3. Create the owner_subscriptions table for audit logging
CREATE TABLE IF NOT EXISTS owner_subscriptions (
  id BIGSERIAL PRIMARY KEY,
  owner_id UUID REFERENCES profiles(id) ON DELETE CASCADE NOT NULL,
  salon_id BIGINT REFERENCES barber_shops(id) ON DELETE CASCADE NOT NULL,
  tier promotion_tier_type NOT NULL,
  status TEXT NOT NULL, -- 'active', 'expired', 'past_due', 'cancelled'
  purchase_source TEXT NOT NULL, -- 'apple', 'google', or 'mock'
  purchase_token TEXT NOT NULL UNIQUE, -- Transaction ID (Apple/Google) or Unique Mock Token
  expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()) NOT NULL,
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT TIMEZONE('utc'::text, NOW()) NOT NULL
);

-- 4. Enable Row Level Security (RLS) on owner_subscriptions
ALTER TABLE owner_subscriptions ENABLE ROW LEVEL SECURITY;

-- 5. RLS Policies
-- Owners can read their own subscriptions
DROP POLICY IF EXISTS "Allow owners to view own subscriptions" ON owner_subscriptions;
CREATE POLICY "Allow owners to view own subscriptions" 
ON owner_subscriptions FOR SELECT TO authenticated
USING (auth.uid() = owner_id);

-- Only backend (service_role) can insert/update subscription logs
DROP POLICY IF EXISTS "Service role absolute write access" ON owner_subscriptions;
CREATE POLICY "Service role absolute write access" 
ON owner_subscriptions FOR ALL TO service_role
USING (true) WITH CHECK (true);

-- ====================================================================
-- SAFE BARBER-SPECIFIC BOOKING TRANSACTION PROCEDURE
-- Enforces per-barber schedule isolation & automatic barber assignment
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
  p_staff_id BIGINT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_assigned_staff_id BIGINT := p_staff_id;
  v_booking_id BIGINT;
  v_total_staff INT;
BEGIN
  -- 1. Idempotency check: Return existing booking if key already exists
  IF EXISTS (SELECT 1 FROM bookings WHERE idempotency_key = p_idempotency_key) THEN
    SELECT id INTO v_booking_id FROM bookings WHERE idempotency_key = p_idempotency_key;
    RETURN jsonb_build_object('booking_id', v_booking_id, 'status', 'already_exists');
  END IF;

  -- Get total staff count registered for this salon
  SELECT COUNT(*) INTO v_total_staff FROM staff WHERE salon_id = p_salon_id;

  -- 2. Staff Conflict & Auto-Assignment Logic
  IF v_assigned_staff_id IS NOT NULL THEN
    -- Specific barber chosen: Ensure THIS barber is not booked during interval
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
    -- "Any Barber" chosen: Find first free barber for this time slot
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
      -- Fallback for shops with no registered staff entries (Shop capacity = 1)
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

  -- 3. Atomic Insertion
  INSERT INTO bookings (
    idempotency_key,
    user_id,
    salon_id,
    service_name,
    price,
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
    p_price,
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

-- ====================================================================
-- REQUEST RESCHEDULE STORED PROCEDURE
-- ====================================================================

CREATE OR REPLACE FUNCTION request_reschedule(
  p_booking_id BIGINT,
  p_new_date TIMESTAMPTZ,
  p_reason TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_booking_date TIMESTAMPTZ;
  v_end_time TIMESTAMPTZ;
  v_duration INTERVAL;
  v_status TEXT;
  v_reschedule_count INT;
  v_reschedule_requested BOOLEAN;
  v_salon_id BIGINT;
  v_staff_id BIGINT;
BEGIN
  SELECT booking_date, end_time, status, COALESCE(reschedule_count, 0), COALESCE(reschedule_requested, FALSE), salon_id, staff_id
  INTO v_booking_date, v_end_time, v_status, v_reschedule_count, v_reschedule_requested, v_salon_id, v_staff_id
  FROM bookings
  WHERE id = p_booking_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: This booking no longer exists.';
  END IF;

  IF v_status NOT IN ('pending', 'accepted') THEN
    RAISE EXCEPTION 'BOOKING_INACTIVE: This booking can no longer be rescheduled.';
  END IF;

  IF p_new_date <= NOW() THEN
    RAISE EXCEPTION 'INVALID_TIME: Pick a future time.';
  END IF;

  IF v_reschedule_requested THEN
    RAISE EXCEPTION 'ALREADY_PENDING: A request is already pending.';
  END IF;

  IF v_reschedule_count >= 1 THEN
    RAISE EXCEPTION 'RESCHEDULE_LIMIT: You can only reschedule once.';
  END IF;

  IF v_booking_date IS NULL OR v_booking_date <= NOW() + INTERVAL '5 hours' THEN
    RAISE EXCEPTION 'TOO_LATE: You can reschedule your appointment only when more than 5 hours remain before your appointment.';
  END IF;

  IF v_end_time IS NOT NULL AND v_booking_date IS NOT NULL AND v_end_time > v_booking_date THEN
    v_duration := v_end_time - v_booking_date;
  ELSE
    v_duration := INTERVAL '30 minutes';
  END IF;

  IF v_staff_id IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM bookings
      WHERE salon_id = v_salon_id
        AND id != p_booking_id
        AND staff_id = v_staff_id
        AND status NOT IN ('cancelled', 'rejected')
        AND booking_date < (p_new_date + v_duration)
        AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > p_new_date
    ) THEN
      RAISE EXCEPTION 'SLOT_CONFLICT: That time isn''t available. Pick another.';
    END IF;
  ELSE
    IF EXISTS (
      SELECT 1 FROM bookings
      WHERE salon_id = v_salon_id
        AND id != p_booking_id
        AND status NOT IN ('cancelled', 'rejected')
        AND booking_date < (p_new_date + v_duration)
        AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > p_new_date
    ) THEN
      RAISE EXCEPTION 'SLOT_CONFLICT: That time isn''t available. Pick another.';
    END IF;
  END IF;

  UPDATE bookings
  SET reschedule_requested = TRUE,
      reschedule_date = p_new_date,
      reschedule_reason = p_reason
  WHERE id = p_booking_id;

  RETURN jsonb_build_object('status', 'requested', 'booking_id', p_booking_id);
END;
$$;

-- ====================================================================
-- ACCEPT RESCHEDULE STORED PROCEDURE
-- ====================================================================

DROP FUNCTION IF EXISTS accept_reschedule(bigint);

CREATE OR REPLACE FUNCTION accept_reschedule(
  p_booking_id BIGINT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_reschedule_date TIMESTAMPTZ;
  v_reschedule_requested BOOLEAN;
  v_status TEXT;
  v_booking_date TIMESTAMPTZ;
  v_end_time TIMESTAMPTZ;
  v_duration INTERVAL;
  v_salon_id BIGINT;
  v_staff_id BIGINT;
BEGIN
  SELECT booking_date, end_time, status, reschedule_date, COALESCE(reschedule_requested, FALSE), salon_id, staff_id
  INTO v_booking_date, v_end_time, v_status, v_reschedule_date, v_reschedule_requested, v_salon_id, v_staff_id
  FROM bookings
  WHERE id = p_booking_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: Booking not found.';
  END IF;

  IF v_status NOT IN ('pending', 'accepted') THEN
    RAISE EXCEPTION 'BOOKING_INACTIVE: This booking is no longer active.';
  END IF;

  IF NOT v_reschedule_requested OR v_reschedule_date IS NULL THEN
    RAISE EXCEPTION 'NO_PENDING_RESCHEDULE: No pending reschedule request for this booking.';
  END IF;

  IF v_reschedule_date <= NOW() THEN
    RAISE EXCEPTION 'INVALID_TIME: Requested reschedule time is already in the past.';
  END IF;

  -- Calculate duration from current booking if available
  IF v_end_time IS NOT NULL AND v_booking_date IS NOT NULL AND v_end_time > v_booking_date THEN
    v_duration := v_end_time - v_booking_date;
  ELSE
    v_duration := INTERVAL '30 minutes';
  END IF;

  -- Check conflict for the new slot using actual booking duration
  IF v_staff_id IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM bookings
      WHERE salon_id = v_salon_id
        AND id != p_booking_id
        AND staff_id = v_staff_id
        AND status NOT IN ('cancelled', 'rejected')
        AND booking_date < (v_reschedule_date + v_duration)
        AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > v_reschedule_date
    ) THEN
      RAISE EXCEPTION 'SLOT_CONFLICT: Selected barber is already booked for this requested time slot.';
    END IF;
  ELSE
    IF EXISTS (
      SELECT 1 FROM bookings
      WHERE salon_id = v_salon_id
        AND id != p_booking_id
        AND status NOT IN ('cancelled', 'rejected')
        AND booking_date < (v_reschedule_date + v_duration)
        AND COALESCE(end_time, booking_date + INTERVAL '30 minutes') > v_reschedule_date
    ) THEN
      RAISE EXCEPTION 'SLOT_CONFLICT: Salon is already booked for this requested time slot.';
    END IF;
  END IF;

  UPDATE bookings
  SET booking_date = v_reschedule_date,
      end_time = v_reschedule_date + v_duration,
      reschedule_count = COALESCE(reschedule_count, 0) + 1,
      reschedule_requested = FALSE,
      reschedule_date = NULL,
      reschedule_reason = NULL
  WHERE id = p_booking_id;

  RETURN jsonb_build_object('status', 'accepted', 'booking_id', p_booking_id);
END;
$$;

-- ====================================================================
-- REJECT RESCHEDULE STORED PROCEDURE
-- ====================================================================

CREATE OR REPLACE FUNCTION reject_reschedule(
  p_booking_id BIGINT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE bookings
  SET reschedule_requested = FALSE,
      reschedule_date = NULL,
      reschedule_reason = NULL
  WHERE id = p_booking_id;

  RETURN jsonb_build_object('status', 'rejected', 'booking_id', p_booking_id);
END;
$$;

-- ====================================================================
-- ACCEPT NORMAL BOOKING STORED PROCEDURE
-- ====================================================================

DROP FUNCTION IF EXISTS accept_booking(bigint);

CREATE OR REPLACE FUNCTION accept_booking(
  p_booking_id BIGINT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE bookings
  SET status = 'accepted'
  WHERE id = p_booking_id;

  RETURN jsonb_build_object('status', 'accepted', 'booking_id', p_booking_id);
END;
$$;

-- ====================================================================
-- REJECT NORMAL BOOKING STORED PROCEDURE
-- ====================================================================

DROP FUNCTION IF EXISTS reject_booking(bigint);

CREATE OR REPLACE FUNCTION reject_booking(
  p_booking_id BIGINT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE bookings
  SET status = 'rejected'
  WHERE id = p_booking_id;

  RETURN jsonb_build_object('status', 'rejected', 'booking_id', p_booking_id);
END;
$$;







