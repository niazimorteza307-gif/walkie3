# ساخت APK (روش آسان، بدون نصب چیزی روی کامپیوتر)

## روش ۱: GitHub Actions (رایگان، حدود ۱۰ دقیقه)
1. در github.com یک حساب بسازید و یک مخزن (Repository) جدید، ترجیحاً Private، ایجاد کنید.
2. **محتویات** پوشه‌ی `walkie` (یعنی `app`، `tools`، `.github`، ...) را در ریشه‌ی مخزن آپلود کنید
   (Add file ← Upload files). پوشه‌ی مخفی `.github` باید حتماً آپلود شود.
3. به تب **Actions** بروید ← «Build APK» ← **Run workflow**.
4. بعد از تمام شدن (علامت سبز)، روی اجرا کلیک کنید و پایین صفحه در بخش **Artifacts** فایل `walkie-apk` را دانلود کنید.
5. zip را باز کنید، `app-release.apk` را به گوشی بفرستید و نصب کنید
   (اجازه‌ی «نصب از منابع ناشناس» را بدهید).

## روش ۲: روی کامپیوتر خودتان
نصب Flutter و Android Studio، سپس:
```bash
cd app
flutter create . --org com.example.walkie --project-name walkie --platforms=android
python3 ../tools/patch_android.py
flutter pub get
flutter build apk --release
```
خروجی: `app/build/app/outputs/flutter-apk/app-release.apk`

## نکته
اگر build خطا داد، متن خطا را برای من بفرستید تا اصلاح کنم (README هم هشدار داده که کد هنوز روی دستگاه تست نشده).
