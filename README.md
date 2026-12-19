# کتابستان احمد — نسخه متصل به Supabase

این نسخه از ظاهر و ساختار اولیه فروشگاه استفاده می‌کند، اما ثبت سفارش آزمایشی در `localStorage` حذف شده است. فهرست کتاب‌ها از جدول `books` خوانده می‌شود و سفارش از طریق Edge Function امن به پایگاه داده ارسال می‌شود.

## فایل‌ها
- `index.html` و `styles.css`: رابط فارسی و واکنش‌گرا
- `app.js`: نمایش کتاب‌ها، جست‌وجو، سبد خرید و ثبت سفارش
- `config.js`: فقط URL پروژه و کلید عمومی Supabase
- `supabase/setup.sql`: تکمیل جدول کتاب‌ها، اصلاح دسترسی مدیر و تابع ثبت اتمیک سفارش
- `supabase/functions/create-order/index.ts`: اعتبارسنجی و ثبت امن سفارش در سمت سرور

## مرحله ۱ — اجرای SQL
در Supabase وارد **SQL Editor** شو، فایل `supabase/setup.sql` را باز کن و تمام محتوای آن را اجرا کن.

این اسکریپت ستون `category` را به جدول کتاب‌ها اضافه می‌کند، policyهای مدیر را با تابع امن بازسازی می‌کند و تابع تراکنشی ثبت سفارش را می‌سازد. سفارش، مشتری، نشانی و اقلام سفارش در یک تراکنش ثبت می‌شوند؛ قیمت از دیتابیس خوانده می‌شود و موجودی هم‌زمان کنترل و کسر می‌شود.

## مرحله ۲ — تنظیم کلیدهای فرانت‌اند
در Supabase از **Project Settings → API** مقدار Project URL و کلید عمومی `anon` یا `publishable` را بردار.
در `config.js` جایگزین کن:
- `YOUR_SUPABASE_PROJECT_URL`
- `YOUR_SUPABASE_ANON_OR_PUBLISHABLE_KEY`

**هرگز کلید `service_role` را در `config.js`، HTML، JavaScript یا مخزن GitHub قرار نده.**

## مرحله ۳ — انتشار Edge Function
تابع `create-order` باید در Supabase مستقر شود و دو secret سمت سرور داشته باشد:
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`

با Supabase CLI (پس از نصب و ورود):

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase secrets set SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVICE_ROLE_KEY
supabase functions deploy create-order
```

Project Ref در آدرس پروژه Supabase یا Project Settings قابل مشاهده است. مقدار service role فقط در دستور تنظیم secret استفاده می‌شود و نباید در فایل‌های سایت ذخیره شود.

## مرحله ۴ — افزودن کتاب
در **Table Editor → books** برای هر کتاب یک ردیف بساز و این موارد را وارد کن:
- `title`, `author`, `category`
- `price` (عدد به تومان)
- `sale_price` (در صورت تخفیف؛ در غیر این صورت خالی)
- `stock_quantity` (موجودی عددی)
- `description`, `cover_url`
- `is_active = true`

تا وقتی قیمت کتاب ثبت نشده باشد، دکمه افزودن به سبد غیرفعال است. تصویر جلد باید یک URL عمومی قابل دسترس باشد.

## مرحله ۵ — آزمایش و انتشار
ابتدا سایت را با یک کتاب آزمایشی دارای قیمت و موجودی در مرورگر اجرا کن. یک سفارش آزمایشی ثبت و وجود آن را در جدول‌های `orders` و `order_items` بررسی کن. سپس فایل‌های پوشه را در ریشه مخزن GitHub با نام `ketabestan-ahmad` قرار بده و GitHub Pages را فعال کن.

## نکات مهم نسخه فعلی
- هزینه ارسال فعلاً صفر ثبت می‌شود؛ مبلغ ارسال و مبلغ نهایی باید پیش از تأیید به مشتری اعلام شود. بعداً می‌توان تعرفه پست یا استعلام زنده را اضافه کرد.
- فهرست استان‌ها و شهرهای پرکاربرد داخل `app.js` است؛ برای پوشش کامل همه شهرها باید داده مرجع کامل شهرها جایگزین شود.
- اعلان ایتا و پنل مدیریت سفارش هنوز پیاده‌سازی نشده‌اند.
- جدول‌های مشتری، نشانی و سفارش نباید policy دسترسی عمومی داشته باشند. کلید service role فقط در Edge Function نگهداری می‌شود.
- قبل از استفاده واقعی، یک سفارش آزمایشی را از ابتدا تا انتها بررسی کن و مقادیر قیمت/موجودی را در دیتابیس کامل کن.
