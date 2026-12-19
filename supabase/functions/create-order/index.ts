import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
});

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ success: false, error: "روش درخواست مجاز نیست." }, 405);

  try {
    const payload = await req.json();
    const customer = payload?.customer;
    const shipping = payload?.shipping;
    const items = payload?.items;
    if (!customer || !shipping || !Array.isArray(items) || items.length < 1 || items.length > 30) {
      return json({ success: false, error: "اطلاعات سفارش کامل یا معتبر نیست." }, 400);
    }
    const phone = String(customer.phone ?? "").trim();
    const postal = String(shipping.postal_code ?? "").trim();
    if (!/^09\d{9}$/.test(phone)) return json({ success: false, error: "شماره همراه معتبر نیست." }, 400);
    if (!/^\d{10}$/.test(postal)) return json({ success: false, error: "کد پستی باید ۱۰ رقم باشد." }, 400);
    if (!String(customer.full_name ?? "").trim() || !String(shipping.province ?? "").trim() ||
        !String(shipping.city ?? "").trim() || !String(shipping.address_line ?? "").trim()) {
      return json({ success: false, error: "اطلاعات گیرنده و نشانی را کامل کن." }, 400);
    }
    const normalizedItems = items.map((item: any) => ({
      book_id: String(item.book_id ?? ""),
      quantity: Number(item.quantity),
    }));
    if (normalizedItems.some((item: any) => !/^[0-9a-f-]{36}$/i.test(item.book_id) ||
        !Number.isInteger(item.quantity) || item.quantity < 1 || item.quantity > 20)) {
      return json({ success: false, error: "تعداد یا شناسه یکی از کتاب‌ها معتبر نیست." }, 400);
    }

    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) throw new Error("تنظیمات سمت سرور کامل نیست.");
    const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
    const { data, error } = await admin.rpc("create_order_transaction", {
      p_payload: {
        customer: {
          full_name: String(customer.full_name).trim().slice(0, 120),
          phone,
          eitaa_username: String(customer.eitaa_username ?? "").trim().slice(0, 80),
        },
        shipping: {
          province: String(shipping.province).trim().slice(0, 80),
          city: String(shipping.city).trim().slice(0, 80),
          address_line: String(shipping.address_line).trim().slice(0, 1000),
          postal_code: postal,
          recipient_phone: phone,
        },
        customer_note: String(payload.customer_note ?? "").trim().slice(0, 1000),
        items: normalizedItems,
      },
    });
    if (error) {
      console.error("create_order_transaction:", error);
      const message = error.message.includes("OUT_OF_STOCK") ? "موجودی یکی از کتاب‌ها کافی نیست." :
        error.message.includes("BOOK_NOT_AVAILABLE") ? "یکی از کتاب‌ها دیگر در دسترس نیست." :
        "ثبت سفارش انجام نشد. لطفاً کمی بعد دوباره تلاش کن.";
      return json({ success: false, error: message }, 400);
    }
    return json({ success: true, order_number: data.order_number });
  } catch (error) {
    console.error(error);
    return json({ success: false, error: "خطای غیرمنتظره در ثبت سفارش." }, 500);
  }
});
