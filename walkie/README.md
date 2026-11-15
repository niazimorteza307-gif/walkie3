# Walkie (بی‌سیم) — نسخه‌ی ترکیبی: آفلاین + اینترنت، با رمزنگاری سرتاسری

## نحوه‌ی کار
دو مسیر ارتباطی هم‌زمان کار می‌کنند و پیام‌ها بین آن‌ها پل می‌شوند:
1. **نزدیک (بدون اینترنت):** بلوتوث/وای‌فای دایرکت با Google Nearby Connections، بُرد حدود ۱۰۰ متر برای هر پرش، با رله‌ی چندمرحله‌ای.
2. **اینترنت (برد نامحدود):** یک بروکر عمومی MQTT با TLS (`broker.hivemq.com`) فقط بسته‌های رمزشده را رد و بدل می‌کند؛ **سرور شخصی لازم نیست.** اگر گوشی‌ای اینترنت دارد، گوشی‌های آفلاین کنارش را هم به دنیای اینترنت وصل می‌کند.

- **حساب:** فقط روی همان گوشی (رمز هش‌شده). صفحه‌ی ورود دارد.
- **کانال:** نام + رمز؛ همه باید همان دو مقدار را وارد کنند. موضوع (topic) اینترنتی از نام+رمز ساخته می‌شود و غریبه‌ها نمی‌توانند آن را حدس بزنند.
- **رمزنگاری:** کلید AES-256 از نام+رمز کانال با PBKDF2 (۱۰۰هزار دور) ساخته می‌شود و همه‌ی بسته‌ها (متن، فایل، صدا، موقعیت) با AES-GCM رمز و احراز می‌شوند. بروکر، گوشی‌های واسطه و افراد بدون رمز فقط داده‌ی نامفهوم می‌بینند و بسته‌ی دست‌کاری‌شده رد می‌شود.
- **پیام:** متن، عکس، فایل، صدا (نگه‌داشتن دکمه)، به همه یا یک نفر.
- **موقعیت:** GPS + «رادار» آفلاین + نقشه با کش دیسک؛ دکمه‌ی دانلود، ناحیه‌ی دیده‌شده را برای استفاده‌ی آفلاین ذخیره می‌کند.
- شب/روز، فارسی/انگلیسی، تاریخ شمسی و میلادی.

## اجرا
```bash
cd app
flutter create . --org com.example.walkie --project-name walkie
flutter pub get
flutter run        # گوشی واقعی اندروید؛ برای تست حداقل دو گوشی
```
### تنظیمات اندروید
1. `android/app/build.gradle` → `minSdkVersion 26`
2. در `AndroidManifest.xml` داخل `<manifest>`:
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
<uses-permission android:name="android.permission.CHANGE_WIFI_STATE"/>
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE"/>
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
<uses-permission android:name="android.permission.BLUETOOTH_SCAN"/>
<uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES" android:usesPermissionFlags="neverForLocation"/>
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
```
3. روی هر گوشی بلوتوث و GPS را روشن کنید.

## محدودیت‌های مهم (صادقانه)
1. **بروکر عمومی = شخص ثالث:** سرویس رایگان است و تضمین پایداری ندارد؛ ممکن است کند یا قطع شود. محتوا رمز است، اما بروکر می‌بیند «یک بسته در یک topic ناشناس منتشر شد» (متادیتا). برای کاربرد جدی، بروکر خودتان را بالا بیاورید و `host` را در `lib/internet.dart` عوض کنید.
2. **فایل از اینترنت حداکثر ۱ مگابایت:** عکس‌های بزرگ‌تر فقط به گوشی‌های نزدیک می‌رسند (اپ پیغام می‌دهد). متن، صدای کوتاه و موقعیت مشکلی ندارند.
3. **رمزنگاری:** امنیت به قدرت رمز کانال بستگی دارد (رمز ضعیف قابل حدس است). همه‌ی اعضای کانال یک کلید مشترک دارند، پس پیام «خصوصی» فقط در رابط کاربری فیلتر می‌شود و برای عضوی که اپ را دست‌کاری کند قابل خواندن است. تغییر رمز کانال = کانال جدید.
4. **اندروید و Google Play Services:** بخش نزدیک روی iOS و گوشی‌های بدون سرویس‌های گوگل کار نمی‌کند (بخش اینترنت کار می‌کند).
5. **نقشه‌ی آفلاین:** فقط ناحیه‌هایی که دیده یا دانلود کرده‌اید (حداکثر ۱۵۰۰ تکه در هر دانلود). سرور رایگان OpenStreetMap برای دانلود انبوه مناسب نیست؛ برای استفاده‌ی گسترده از سرویس تایل مجاز یا سرور تایل خودتان استفاده کنید. رادار همیشه آفلاین کار می‌کند.
6. **فرکانس رادیویی (RF):** گوشی فرستنده‌ی رادیویی ندارد؛ این پروژه RF واقعی (UHF/VHF) ندارد.
7. **صدا زنده نیست:** بعد از رها کردن دکمه، کلیپ رمزشده ارسال و پخش می‌شود.
8. **آزمایش‌نشده:** این کد اینجا اجرا یا روی گوشی تست نشده (Flutter در محیط من نیست). احتمال دارد در اولین build به اصلاحات کوچک نیاز باشد، مخصوصاً در `lib/mesh.dart`، `lib/internet.dart` و `lib/tilecache.dart` که به API افزونه‌ها وابسته‌اند.
