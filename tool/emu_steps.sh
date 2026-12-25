tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
tap 1005 135 3; shot a2-gear; adb shell input keyevent 4; sleep 2
tap 900 1275 4; shot a3-xemtiep; adb shell input keyevent 4; sleep 3
tap 724 2244 0.15; shot b0-mid-slide; sleep 3; shot b1-filmtab
tap 540 1825 0.15; shot b2-film-mid; sleep 4; shot b3-film
adb shell input keyevent 4; sleep 3
tap 908 2244 4; shot c1-settings; adb shell input keyevent 4; sleep 3
tap 354 2244 4; shot d1-music
tap 540 2244 3; shot d2-home
tap 168 2244 6; shot d3-youtube
