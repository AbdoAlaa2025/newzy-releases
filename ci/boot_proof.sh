#!/bin/bash
# دليل من الملف نفسه: بنثبّت نسخة أقدم، بنفتح اللعبة، وبنسيب التحديث الحقيقي يظهر، وبعدين نصوّر.
set -euo pipefail
PROBE_URL="${PROBE_URL:-https://github.com/AbdoAlaa2025/newzy-releases/releases/download/v0.9.125-vc169/newzy-life-0.9.125.apk}"
echo "— تثبيت النسخة القديمة"
adb install -r app.apk
adb shell pm list packages | grep -F "$PKG" || { echo "::error::الحزمة مش متسطبة"; exit 1; }

# منع رسالة «Viewing full screen» بتاعة أندرويد إنها تغطي الشاشة
adb shell settings put secure immersive_mode_confirmations confirmed || true

dismiss_anr() {
  adb shell uiautomator dump /sdcard/anr.xml >/dev/null 2>&1 || true
  adb pull /sdcard/anr.xml /tmp/anr.xml >/dev/null 2>&1 || true
  local XY
  XY=$(python3 ci/find_anr_wait.py /tmp/anr.xml 2>/dev/null || echo "")
  if [ -n "$XY" ]; then
    echo "ANR_DISMISS at $XY"
    adb shell input tap $XY || true
    sleep 2
  fi
}


net_probe() {
  echo "— فحص الشبكة للـCDN من جوه المحاكي"
  adb shell 'ping -c1 -W2 github.com' 2>&1 | tail -2 || true
  adb shell 'ping -c1 -W2 objects.githubusercontent.com' 2>&1 | tail -2 || true
  echo "NET_HEAD_START"
  adb shell "timeout 25 toybox wget -S -O /dev/null '$PROBE_URL' 2>&1 | head -14" 2>&1 | head -16 || true
  echo "NET_HEAD_END"
  adb shell "timeout 25 toybox wget -O /dev/null '$PROBE_URL' 2>&1 | tail -3" 2>&1 | tail -4 || true
}


# — لوج النظام الكامل: قتل العملية / نفاد ذاكرة / ANR
sys_probe() {
  adb logcat -d > syslog.txt 2>/dev/null || true
  echo "SYS_FATAL=$(grep -c 'FATAL EXCEPTION' syslog.txt 2>/dev/null || echo 0)"
  echo "SYS_LMK=$(grep -c 'lowmemorykiller\|lmkd' syslog.txt 2>/dev/null || echo 0)"
  echo "SYS_ANR=$(grep -c 'ANR in' syslog.txt 2>/dev/null || echo 0)"
  grep -E 'FATAL EXCEPTION|lowmemorykiller|lmkd|ANR in' syslog.txt 2>/dev/null | tail -12 || true
}

echo "— فتح اللعبة"
APP_UP=0
for try in 1 2 3 4 5; do
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  adb shell am start -n "$PKG/com.godot.game.GodotApp" >/dev/null 2>&1 || true
  sleep 10
  if adb shell pidof "$PKG" >/dev/null 2>&1; then
    echo "APP_PID=$(adb shell pidof "$PKG" | tr -d '\r') after ${try}x10s"
    APP_UP=1
    break
  fi
  echo "app_start_try_${try}: مش شغالة لسه"
  dismiss_anr
done
[ "$APP_UP" = "1" ] || { echo "::error::العملية مش شغالة"; exit 1; }

echo "— سطر الإصدار اللي التطبيق شايفه"
adb logcat -c || true
sleep 2

if [ "${UPDATE_CYCLE:-0}" = "1" ]; then net_probe; fi
echo "— نستنى شاشة التحميل + فحص التحديث"
for i in $(seq 1 12); do
  sleep 5
  dismiss_anr
  adb exec-out screencap -p > "boot-$i.png" || true
  if adb logcat -d 2>/dev/null | grep -q 'BOOT_UPDATE kind='; then
    echo "ظهر كارت التحديث عند المحاولة $i"
    sleep 3
    adb exec-out screencap -p > boot-card.png || true
    break
  fi
done

adb logcat -d > logcat.txt 2>/dev/null || true
sys_probe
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
  PID_BEFORE=$(adb shell pidof "$PKG" | tr -d '\r' || true)
  echo "PID_BEFORE=$PID_BEFORE"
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
  PID_AFTER=$(adb shell pidof "$PKG" | tr -d '\r' || true)
  echo "PID_AFTER=$PID_AFTER"
  if [ "$PID_BEFORE" != "$PID_AFTER" ]; then echo "PROCESS_RESTARTED — العملية اتغيّرت: قبل=$PID_BEFORE بعد=$PID_AFTER"; fi
  adb logcat -d -b crash > crash.txt 2>/dev/null || true
  adb logcat -d -b events 2>/dev/null | grep -E "am_crash|am_kill|am_proc_died|am_anr|am_low_memory" > events.txt || true
  adb shell dumpsys meminfo "$PKG" > meminfo.txt 2>/dev/null || true
  adb shell dumpsys activity processes 2>/dev/null | grep -iE "newzy|lowmem|kill" > procs.txt || true
  echo "=== CRASH ==="; tail -25 crash.txt || true
  echo "=== EVENTS ==="; cat events.txt || true
  echo "=== MEM ==="; grep -iE "TOTAL|TOTAL PSS|Java Heap|Native Heap" meminfo.txt | head -5 || true
  adb logcat -d 2>/dev/null | grep -E 'PLAY_STEP|PLAY done|HOME|BOOT_STEP' > play-log.txt || true
  echo "PLAY_LOG_LINES=$(wc -l < play-log.txt)"
  cat play-log.txt || true
fi

# — دورة التحديث من جوه اللعبة: كارت → تنزيل → شاشة تثبيت النظام → النسخة الجديدة
if [ "${UPDATE_CYCLE:-0}" = "1" ]; then
  echo "== دورة التحديث =="
  adb shell appops set "$PKG" REQUEST_INSTALL_PACKAGES allow || true
  adb shell settings put global hide_error_dialogs 1 || true
  adb shell settings put secure anr_show_background 0 || true
  adb shell settings put global window_animation_scale 0 || true
  adb shell settings put global transition_animation_scale 0 || true
  adb shell settings put global animator_duration_scale 0 || true
  # ممنوع force-stop: بيسيب الشاشة على اللانشر، واللانشر بيرمي ANR وياكل الدوسة.
  adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
  adb logcat -c || true
  open_app() { adb shell am start -n "$PKG/com.godot.game.GodotApp" >/dev/null 2>&1 || true; }
  open_app
  FOC=""
  for i in $(seq 1 20); do
    sleep 2
    FOC=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r')
    case "$FOC" in *"$PKG"*) echo "UPD_FOCUS_OK after ${i}x2s"; break;; esac
    if [ "$i" = "5" ]; then
      echo "— am start مكفاش، بنجرّب monkey"
      adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
    fi
    if [ "$i" = "10" ]; then
      echo "— لسه بره، force-stop + monkey"
      adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
      adb shell am force-stop "$PKG" || true
      sleep 2
      adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
    fi
  done
  echo "UPD_FOCUS=$FOC"
  case "$FOC" in
    *"$PKG"*) ;;
    *)
      adb shell uiautomator dump /sdcard/ui2.xml >/dev/null 2>&1 || true
      adb pull /sdcard/ui2.xml ui2.xml >/dev/null 2>&1 || true
      WAITBTN=$(python3 ci/find_install_btn.py ui2.xml 2>/dev/null || echo "")
      echo "ANR_WAIT_BTN=$WAITBTN"
      if [ -n "$WAITBTN" ]; then adb shell input tap $WAITBTN || true; sleep 3; fi
      adb shell am start -n "$PKG/com.godot.game.GodotApp" >/dev/null 2>&1 || true
      sleep 8
      FOC=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r')
      echo "UPD_FOCUS2=$FOC"
      ;;
  esac
  CARD=0
  COORD="0 0"
  for i in $(seq 1 18); do
    sleep 4
    adb exec-out screencap -p > "upd-$i.png" || true
    COORD=$(python3 ci/find_pink.py "upd-$i.png" 2>/dev/null | head -1)
    [ -z "$COORD" ] && COORD="0 0"
    if [ "$COORD" != "0 0" ]; then
      echo "الكارت ظهر عند المحاولة $i — الزرار الوردي في $COORD"
      CARD=1
      cp "upd-$i.png" upd-card.png || true
      break
    fi
  done
  adb logcat -d 2>/dev/null | grep -E 'BOOT_UPDATE|UPD_' > upd-log.txt || true
  echo "UPD_LOG_LINES=$(wc -l < upd-log.txt)"
  cat upd-log.txt || true
  if [ "$CARD" = "1" ]; then
    # الزرار الأساسي الوردي — بنلاقيه بالبكسل مش بالإحداثيات
    echo "PINK_BUTTON=$COORD"
    if [ "$COORD" != "0 0" ]; then
      adb logcat -c || true
      adb shell input tap $COORD || true
      sleep 3
      echo "=== بعد الدوسة ==="
      adb logcat -d 2>/dev/null | grep -E "UPD_PATH|UPD_STREAM|UPD_SAY|NewzyInstall" | tail -20 || true
      echo "TAP_LOG_DONE"
      for i in $(seq 1 150); do
        sleep 5
        adb exec-out screencap -p > "dl-$i.png" || true
        FOC=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r')
        echo "dl-$i focus=$FOC"
        if [ $((i % 10)) -eq 0 ]; then
          echo "--- DL_SNAP $i ---"
          adb logcat -d 2>/dev/null | grep -E "UPD_TICK|UPD_HB|UPD_STREAM|UPD_PATH|UPD_PROGRESS" | tail -6 || true
        fi
        case "$FOC" in *packageinstaller*|*PackageInstaller*) echo "شاشة تثبيت النظام ظهرت"; break;; esac
      done
      # تثبيت من شاشة النظام عبر uiautomator (دي views حقيقية، مش سطح Godot)
      # شاشة التثبيت بتمر بمرحلة «Staging app…» قبل ما زرار التثبيت يظهر —
      # بنستنى لحد 3 دقايق ونسأل كل 5 ثواني.
      INSTALL=""
      for k in $(seq 1 36); do
        adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
        adb pull /sdcard/ui.xml ui.xml >/dev/null 2>&1 || true
        INSTALL=$(python3 ci/find_install_btn.py ui.xml 2>/dev/null || echo "")
        if [ -n "$INSTALL" ]; then echo "INSTALL_BTN_FOUND after ${k}x5s: $INSTALL"; break; fi
        if [ $((k % 4)) -eq 0 ]; then
          echo "install_wait_${k}: $(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r')"
        fi
        sleep 5
      done
      echo "INSTALL_BTN=$INSTALL"
      if [ -n "$INSTALL" ]; then
        adb shell input tap $INSTALL || true
        sleep 8
        adb exec-out screencap -p > upd-after-install.png || true
        # بعد الدوسة: نستنى التثبيت يخلص (الشاشة بتقفل) لحد 3 دقايق
        for k in $(seq 1 36); do
          FOC2=$(adb shell dumpsys window 2>/dev/null | grep mCurrentFocus | tr -d '\r' || true)
          case "$FOC2" in
            *packageinstaller*) sleep 5 ;;
            *) echo "installer_closed after ${k}x5s: $FOC2"; break ;;
          esac
        done
        sleep 5
        adb exec-out screencap -p > upd-after-install2.png || true
        # لو ظهر «App installed» فيه زرار Open — ندوسه عشان اللعبة تفتح بالإصدار الجديد
        adb shell uiautomator dump /sdcard/ui3.xml >/dev/null 2>&1 || true
        adb pull /sdcard/ui3.xml ui3.xml >/dev/null 2>&1 || true
        OPEN=$(python3 ci/find_install_btn.py ui3.xml 2>/dev/null || echo "")
        echo "OPEN_BTN=$OPEN"
        if [ -n "$OPEN" ]; then adb shell input tap $OPEN || true; sleep 10; fi
      fi
      # حجم ملف التحديث اللي اللعبة نزّلته على الجهاز (لو نزّلت)
      set +e
      for d in /sdcard/Android/data/$PKG/files /sdcard/Android/data/$PKG/files/updates; do
        adb shell "ls -l $d 2>/dev/null" | grep -i apk || true
      done
      adb shell "du -a /sdcard/Android/data/$PKG 2>/dev/null" | grep -i apk | head -5 || true
      VC=$(adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionCode | tr -d '\r')
      echo "INSTALLED_VERSION_CODE=$VC"
      adb shell pm dump "$PKG" 2>/dev/null | grep -m1 versionName || true
      set -e
      adb shell am start -n "$PKG/com.godot.game.GodotApp" >/dev/null 2>&1 || true
      sleep 25
      adb exec-out screencap -p > upd-new-version.png || true
      adb logcat -d 2>/dev/null | grep -E 'BOOT_STEP|BOOT done|BOOT_UPDATE|UPD_PATH|UPD_STREAM|UPD_SAY|install_called|UPD_DONE' > upd-log2.txt || true
      cat upd-log2.txt || true
    fi
  fi
fi
