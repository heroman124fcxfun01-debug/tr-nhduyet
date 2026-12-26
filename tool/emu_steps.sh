tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
ms(){ echo "== $1" >> /tmp/shots/media.txt; adb shell dumpsys media_session | grep -A14 "cubix_youtube" | grep -E "state=PlaybackState" | head -1 | cut -c1-90 >> /tmp/shots/media.txt; }
sleep 40
tap 168 2244 12; shot z0-home
tap 540 520 9; ms playing
{ echo "== notification"; adb shell dumpsys notification --noredact | grep -A30 "NotificationRecord.*com.cubix" | grep -E "NotificationRecord|android.title|android.text|actions=|category=" | head -12; echo "== services"; adb shell dumpsys activity services com.cubix.cubix | grep -E "ServiceRecord|isForeground|foregroundServiceType|types=" | head -12; } >> /tmp/shots/media.txt
tap 138 1071 3; shot z1-sheet
adb shell input keyevent KEYCODE_BACK; sleep 2
tap 450 1071 7; shot z2-audio; ms audio-only
tap 450 1071 7; ms video-again
tap 540 366 1; tap 1020 618 5; shot z3-full
adb shell input keyevent KEYCODE_BACK; sleep 4; shot z4-portrait; ms portrait
adb shell cmd statusbar expand-notifications; sleep 6; shot z5-noti
adb shell cmd statusbar collapse; sleep 2
adb shell input keyevent KEYCODE_BACK; sleep 3
tap 490 2244 3; shot z6-history
tap 1002 2040 3; shot z7-closed; ms closed
tap 771 2244 14; shot z8-web
