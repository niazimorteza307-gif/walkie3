@echo off
setlocal
REM Build Diag Andriod APK (Debug)
REM Requires: Android Studio / Android SDK (platform 34, build-tools) and JDK 17+
REM Open this folder in Android Studio and use: Build > Build APK(s)

set "JAVA_HOME=C:\Program Files\Android\Android Studio\jbr"
set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
set "PATH=%JAVA_HOME%\bin;%PATH%"

where gradle >nul 2>nul
if %errorlevel%==0 (
  call gradle assembleDebug
) else (
  echo Gradle not found. Open this project in Android Studio and build APK from menu:
  echo   Build ^> Build Bundle(s) / APK(s) ^> Build APK(s)
  echo Output: app\build\outputs\apk\debug\app-debug.apk
  exit /b 1
)
endlocal
