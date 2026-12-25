tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
tap 724 2244 4; shot b1-filmtab
tap 540 1825 0.2; shot b2-film-200ms; sleep 4; shot b3-film-4s
adb shell input keyevent 4; sleep 3; shot b4-back
tap 168 2244 5; shot b5-youtube
tap 354 2244 5; shot b6-music
tap 540 2244 4; shot c1-home
tap 150 1800 15; shot c2-web
tap 1005 2070 3; shot c3-web-botright
adb shell input keyevent 4; sleep 2
tap 1005 135 3; shot c4-web-topright
