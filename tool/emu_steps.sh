tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
tap 900 1275 0.3; shot a2-xemtiep-300ms; sleep 4; shot a3-xemtiep-4s
adb shell input keyevent 4; sleep 2; shot a4-back
tap 724 2244 3; shot b1-filmtab
tap 180 700 4; shot b2-tap-film
adb shell input keyevent 4; sleep 2
tap 168 2244 4; shot b3-youtube
tap 908 2244 3; shot c1-settings-tab
tap 540 2244 3; shot c2-home
tap 150 1800 10; shot c3-web
tap 1005 2070 3; shot c4-webgear
