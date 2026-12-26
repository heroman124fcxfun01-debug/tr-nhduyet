tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
# mở sẵn các trang một lượt
tap 168 2244 8; tap 1005 2244 3; tap 354 2244 4; tap 540 2244 12; shot a2-ytm
adb shell screenrecord --time-limit 25 --size 540x1170 /sdcard/sw.mp4 & r=$!
sleep 1
tap 1005 2244 2; tap 459 2244 3
tap 354 2244 3
tap 1005 2244 2; tap 168 2244 3
tap 1005 2244 2; tap 459 2244 3
wait $r; adb pull /sdcard/sw.mp4 /tmp/shots/sw.mp4
