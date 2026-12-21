#!/bin/bash
# دليل من الملف نفسه: بنثبّت نسخة أقدم، بنفتح اللعبة، وبنسيب التحديث الحقيقي يظهر، وبعدين نصوّر.
set -euo pipefail
echo "— تثبيت النسخة القديمة"
adb install -r app.apk
adb shell pm list packages | grep -F "$PKG" || { echo "::error::الحزمة مش متسطبة"; exit 1; }

# منع رسالة «Viewing full screen» بتاعة أندرويد إنها تغطي الشاشة
adb shell settings put secure immersive_mode_confirmations confirmed || true

echo "— فتح اللعبة"
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 8
adb shell pidof "$PKG" || { echo "::error::العملية مش شغالة"; exit 1; }

echo "— سطر الإصدار اللي التطبيق شايفه"
adb logcat -c || true
sleep 2

echo "— نستنى شاشة التحميل + فحص التحديث"
for i in $(seq 1 12); do
  sleep 5
  adb exec-out screencap -p > "boot-$i.png" || true
  if adb logcat -d 2>/dev/null | grep -q 'BOOT_UPDATE kind='; then
    echo "ظهر كارت التحديث عند المحاولة $i"
    sleep 3
    adb exec-out screencap -p > boot-card.png || true
    break
  fi
done

adb logcat -d > logcat.txt 2>/dev/null || true
grep -E 'BOOT_STEP|BOOT done|BOOT_UPDATE|FIRST_RUN' logcat.txt > boot-log.txt 2>/dev/null || true
cat boot-log.txt || true
adb exec-out screencap -p > boot-final.png || true
ls -l boot-*.png || true

# — الخطوة الرابعة: شاشة التحميل التانية بعد ما اللاعب يختار
if [ -n "${NEXT_APK_URL:-}" ]; then
  echo "— تثبيت النسخة الجديدة فوق القديمة (الحفظ بيفضل)"
  curl -sSL --retry 3 -o next.apk "$NEXT_APK_URL"
  adb install -r next.apk
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 30
  adb exec-out screencap -p > start-continue.png || true
  # منع ديالوجات النظام («التطبيق مش بيستجيب») من إنها تاكل اللمس.
  # ممنوع تعطيل اللانشر: ده بيعمل ريستارت لأندرويد وبيسيب الشاشة من غير نافذة مقدمة.
  adb shell settings put global hide_error_dialogs 1 || true
  adb shell svc power stayon true || true
  adb shell settings put global window_animation_scale 0 || true
  adb shell settings put global transition_animation_scale 0 || true
  adb shell settings put global animator_duration_scale 0 || true

  # بنفتح التطبيق بنفسنا ونستنى لحد ما نافذته تبقى في المقدمة فعلاً
  adb shell am force-stop "$PKG" || true
  sleep 2
  adb shell am start -n "$PKG/com.godot.game.GodotApp" >/dev/null 2>&1 || \
    adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  FOCUS=""
  for i in $(seq 1 25); do
    sleep 2
    FOCUS=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r')
    case "$FOCUS" in *"$PKG"*) echo "FOCUS_OK after ${i}x2s"; break;; esac
    if [ "$i" = "12" ]; then
      adb shell am start -n "$PKG/com.godot.game.GodotApp" >/dev/null 2>&1 || true
    fi
  done
  echo "FOCUS=$FOCUS"
  case "$FOCUS" in *"$PKG"*) echo "FOCUS_OK";; *) echo "FOCUS_BAD";; esac
  sleep 3
  adb exec-out screencap -p > pre-tap.png || true
  MD5A=$(md5sum pre-tap.png | cut -d' ' -f1)
  echo "— دوسة كمّل من حيث ما وقفت"
  adb shell input tap 1535 876 || true
  sleep 2
  adb exec-out screencap -p > loading2-a.png || true
  MD5B=$(md5sum loading2-a.png | cut -d' ' -f1)
  echo "TAP md5_before=$MD5A md5_after=$MD5B"
  if [ "$MD5A" = "$MD5B" ]; then
    echo "TAP_LOST — محاولة تانية بضغطة أطول"
    adb shell input swipe 1535 876 1535 876 160 || true
    sleep 2
    adb exec-out screencap -p > loading2-b.png || true
    MD5C=$(md5sum loading2-b.png | cut -d' ' -f1)
    echo "TAP2 md5=$MD5C"
  else
    cp loading2-a.png loading2-b.png || true
  fi
  sleep 6
  adb exec-out screencap -p > play-6s.png || true
  sleep 8
  adb exec-out screencap -p > play-attempt2.png || true
  adb logcat -d 2>/dev/null | grep -E 'PLAY_STEP|PLAY done|HOME|BOOT_STEP' > play-log.txt || true
  echo "PLAY_LOG_LINES=$(wc -l < play-log.txt)"
  cat play-log.txt || true
fi
