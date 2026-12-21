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
  # اقفل أي ديالوج ANR (المحاكي بيهنج) قبل الدوسة
  adb shell input keyevent 4 || true
  sleep 1
  # منع اللانشر من إنه ياكل اللمس (ديالوج "Pixel Launcher isn't responding")
  LCH=$(adb shell pm list packages 2>/dev/null | grep -i launcher | head -1 | sed 's/package://' | tr -d '\r')
  echo "LAUNCHER=$LCH"
  if [ -n "$LCH" ]; then adb shell pm disable-user --user 0 "$LCH" >/dev/null 2>&1 || true; fi
  adb shell settings put global window_animation_scale 0 || true
  adb shell settings put global transition_animation_scale 0 || true
  adb shell settings put global animator_duration_scale 0 || true
  adb shell input keyevent 4 || true
  sleep 1
  FOCUS=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r')
  echo "FOCUS=$FOCUS"
  adb exec-out screencap -p > pre-tap.png || true
  MD5A=$(md5sum pre-tap.png | cut -d' ' -f1)
  echo "— دوسة كمّل من حيث ما وقفت"
  adb shell input tap 1536 870 || true
  sleep 1
  adb exec-out screencap -p > loading2-a.png || true
  MD5B=$(md5sum loading2-a.png | cut -d' ' -f1)
  echo "TAP md5_before=$MD5A md5_after=$MD5B"
  case "$FOCUS" in *com.abdoalaa.newzylife*) echo "FOCUS_OK";; *) echo "FOCUS_BAD";; esac
  if [ "$MD5A" = "$MD5B" ]; then echo "TAP_LOST"; fi
  sleep 4
  adb exec-out screencap -p > loading2-b.png || true
  # محاولة تانية لو الديالوج لسه
  adb shell input keyevent 4 || true
  adb shell input tap 1536 870 || true
  sleep 6
  adb exec-out screencap -p > play-attempt2.png || true
  adb logcat -d 2>/dev/null | grep -E 'PLAY_STEP|PLAY done' > play-log.txt || true
  cat play-log.txt || true
fi
