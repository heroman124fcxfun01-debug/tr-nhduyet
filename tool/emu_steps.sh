tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
rec(){ adb shell screenrecord --time-limit 4 --size 540x1170 /sdcard/$1.mp4 & r=$!; sleep 1; tap $2 $3 4; wait $r; adb pull /sdcard/$1.mp4 /tmp/shots/$1.mp4; }
rec open1 900 1275; shot a2-film
adb shell input keyevent 4; sleep 3
tap 724 2244 3
rec open2 540 1825; shot a3-film2
