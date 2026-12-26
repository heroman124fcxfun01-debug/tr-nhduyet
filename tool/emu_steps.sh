tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
ms(){ echo "== $1" >> /tmp/shots/media.txt; adb shell dumpsys media_session | grep -A14 "cubix_youtube" | grep -E "cubix_youtube|state=PlaybackState|metadata" | head -6 >> /tmp/shots/media.txt; }
sleep 40
tap 168 2244 12; shot y1-home
tap 540 520 8; shot y2-player; ms playing
tap 540 366 1; shot y3-controls
adb shell input keyevent KEYCODE_HOME; sleep 6; shot y4-pip; ms pip
adb shell cmd statusbar expand-notifications; sleep 3; shot y5-noti
adb shell cmd statusbar collapse; sleep 1
adb shell input keyevent KEYCODE_SLEEP; sleep 8; ms screen-off-1; sleep 6; ms screen-off-2
adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard; sleep 2
adb shell monkey -p com.cubix.cubix -c android.intent.category.LAUNCHER 1; sleep 6; shot y6-back
adb shell input keyevent KEYCODE_BACK; sleep 3; shot y7-mini; ms mini
tap 168 2244 2; tap 908 2244 1; shot y8-dock
sleep 5; tap 910 2244 2; shot y9
