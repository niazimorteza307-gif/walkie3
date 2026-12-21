Diag Andriod (AutoDiag Pro)
===========================

قابلیت‌های این نسخه (واقعی / بدون شبیه‌سازی):
- اتصال واقعی به ELM327 از طریق Bluetooth SPP (Pair شده) یا WiFi TCP (پیش‌فرض 192.168.0.10:35000)
- خواندن VIN، خواندن/پاک کردن DTC، داده زنده (RPM/Speed/Coolant/Load/Throttle/MAP/Voltage)
- منوی/بخش «دستیار هوش مصنوعی تشخیص عیب» (AI Diagnostic Assistant - آفلاین، Rule-based):
  - تحلیل علت احتمالی بر اساس داده واقعی خوانده‌شده از خودرو (DTC + Live Data)
  - نمایش قطعه/بخش درگیر (Affected part) به صورت مشخص
  - ارائه راه‌حل رفع ایراد (FA/EN)
- خروجی گزارش دوزبانه (فارسی/English) به صورت فایل متنی در:
  Android/data/com.autodiag.pro/files/reports/

ساخت APK:
1) Android Studio را باز کنید و این پوشه را Open کنید.
2) اگر SDK/Gradle Sync خواست، تایید کنید (Android SDK Platform 34 + Build-Tools).
3) Build > Build Bundle(s) / APK(s) > Build APK(s)
4) خروجی:
   app/build/outputs/apk/debug/app-debug.apk

نکته مهم:
- فقط ELM327 واقعی. داده جعلی تولید نمی‌شود.
- اتصال BLE پشتیبانی نمی‌شود (فقط SPP/WiFi).
- تحلیل هوش مصنوعی راهنماست و جایگزین تست قطعی تعمیرکار نیست.