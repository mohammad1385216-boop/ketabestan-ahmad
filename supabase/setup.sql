-- کتابستان احمد | تکمیل اتصال Supabase
-- این اسکریپت را پس از ساخت جدول‌های اولیه در SQL Editor اجرا کنید.

-- فیلد دسته‌بندی در نسخه اولیه جدول books وجود نداشت.
ALTER TABLE public.books ADD COLUMN IF NOT EXISTS category text NOT NULL DEFAULT 'سایر';

-- تابع تشخیص مدیر: جلوگیری از ارجاع مستقیم policy به جدولی که خودش RLS دارد.
CREATE OR REPLACE FUNCTION public.is_admin_user()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.admin_users au
    WHERE au.user_id = (SELECT auth.uid()) AND au.role = 'admin'
  );
$$;
REVOKE ALL ON FUNCTION public.is_admin_user() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_admin_user() TO authenticated;

-- بازسازی policyهای مدیریت کتاب با تابع امن.
DROP POLICY IF EXISTS "Admins can insert books" ON public.books;
DROP POLICY IF EXISTS "Admins can update books" ON public.books;
DROP POLICY IF EXISTS "Admins can delete books" ON public.books;
CREATE POLICY "Admins can insert books" ON public.books
  FOR INSERT TO authenticated WITH CHECK (public.is_admin_user());
CREATE POLICY "Admins can update books" ON public.books
  FOR UPDATE TO authenticated USING (public.is_admin_user()) WITH CHECK (public.is_admin_user());
CREATE POLICY "Admins can delete books" ON public.books
  FOR DELETE TO authenticated USING (public.is_admin_user());

-- ثبت اتمیک سفارش: قیمت از دیتابیس خوانده می‌شود، موجودی قفل و کسر می‌شود.
CREATE OR REPLACE FUNCTION public.create_order_transaction(p_payload jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_customer_id uuid;
  v_address_id uuid;
  v_order_id uuid;
  v_order_number bigint;
  v_item jsonb;
  v_book public.books%ROWTYPE;
  v_qty integer;
  v_subtotal numeric(12,2) := 0;
  v_shipping_cost numeric(12,2) := 0;
  v_discount numeric(12,2) := 0;
  v_total numeric(12,2);
  v_line_total numeric(12,2);
  v_customer jsonb := p_payload->'customer';
  v_shipping jsonb := p_payload->'shipping';
BEGIN
  IF jsonb_typeof(p_payload->'items') <> 'array' OR jsonb_array_length(p_payload->'items') < 1 THEN
    RAISE EXCEPTION 'INVALID_ITEMS';
  END IF;

  INSERT INTO public.customers (full_name, phone, eitaa_username)
  VALUES (v_customer->>'full_name', v_customer->>'phone', NULLIF(v_customer->>'eitaa_username',''))
  ON CONFLICT (phone) DO UPDATE SET
    full_name = EXCLUDED.full_name,
    eitaa_username = COALESCE(EXCLUDED.eitaa_username, public.customers.eitaa_username)
  RETURNING id INTO v_customer_id;

  INSERT INTO public.addresses
    (customer_id, province, city, address_line, postal_code, recipient_phone, is_default)
  VALUES
    (v_customer_id, v_shipping->>'province', v_shipping->>'city', v_shipping->>'address_line',
     v_shipping->>'postal_code', v_shipping->>'recipient_phone', false)
  RETURNING id INTO v_address_id;

  INSERT INTO public.orders
    (customer_id, address_id, status, payment_status, subtotal, shipping_cost, discount, total,
     shipping_province, shipping_city, shipping_address, shipping_postal_code, shipping_recipient_phone, customer_note)
  VALUES
    (v_customer_id, v_address_id, 'pending', 'unpaid', 0, 0, 0, 0,
     v_shipping->>'province', v_shipping->>'city', v_shipping->>'address_line',
     v_shipping->>'postal_code', v_shipping->>'recipient_phone', NULLIF(p_payload->>'customer_note',''))
  RETURNING id, order_number INTO v_order_id, v_order_number;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'items') LOOP
    v_qty := (v_item->>'quantity')::integer;
    SELECT * INTO v_book FROM public.books
      WHERE id = (v_item->>'book_id')::uuid AND is_active = true
      FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'BOOK_NOT_AVAILABLE'; END IF;
    IF v_qty < 1 OR v_qty > 20 OR v_book.stock_quantity < v_qty THEN
      RAISE EXCEPTION 'OUT_OF_STOCK';
    END IF;
    v_line_total := COALESCE(v_book.sale_price, v_book.price) * v_qty;
    IF COALESCE(v_book.sale_price, v_book.price) IS NULL OR COALESCE(v_book.sale_price, v_book.price) <= 0 THEN
      RAISE EXCEPTION 'BOOK_NOT_AVAILABLE';
    END IF;
    v_subtotal := v_subtotal + v_line_total;
    INSERT INTO public.order_items (order_id, book_id, book_title, unit_price, quantity, line_total)
    VALUES (v_order_id, v_book.id, v_book.title, COALESCE(v_book.sale_price, v_book.price), v_qty, v_line_total);
    UPDATE public.books SET stock_quantity = stock_quantity - v_qty WHERE id = v_book.id;
  END LOOP;

  v_total := v_subtotal + v_shipping_cost - v_discount;
  UPDATE public.orders SET subtotal = v_subtotal, shipping_cost = v_shipping_cost,
    discount = v_discount, total = v_total WHERE id = v_order_id;
  RETURN jsonb_build_object('order_number', v_order_number, 'total', v_total);
END;
$$;

REVOKE ALL ON FUNCTION public.create_order_transaction(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_order_transaction(jsonb) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_order_transaction(jsonb) TO service_role;

-- نکته: هیچ policy عمومی برای customers / addresses / orders / order_items نسازید.
-- هزینه ارسال فعلاً صفر ثبت می‌شود تا مدیر پس از بررسی مقصد آن را تعیین کند.
