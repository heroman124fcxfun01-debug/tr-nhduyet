tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
tap 168 2244 8; shot a2-youtube
tap 1005 2244 3; shot a3-maindock
tap 459 2244 0.1; shot a4-to-home-mid; sleep 3; shot a5-home
tap 354 2244 4; shot b1-music
tap 540 2244 0.8; shot b2-ytm-load; sleep 3; shot b3-ytm-4s; sleep 10; shot b4-ytm-14s
tap 1005 2244 3; shot b5-maindock
tap 459 2244 4; shot c1-home
tap 168 2244 4; shot c2-youtube-again
