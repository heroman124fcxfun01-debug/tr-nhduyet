tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
tap 168 2244 0.1; shot a2-yt-mid; sleep 6; shot a3-youtube
tap 540 2244 4; shot a4-back
tap 354 2244 4; shot b1-music
tap 540 2244 0.5; shot b2-web-loading; sleep 12; shot b3-web-12s
tap 1005 2244 4; shot b4-dock
tap 540 2244 4; shot b5-home
tap 724 2244 4; shot c1-film
