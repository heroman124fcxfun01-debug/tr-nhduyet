tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45; shot a1-home
# vào YouTube cho trang tải xong
tap 168 2244 14; shot a2-yt
adb shell screenrecord --time-limit 30 --size 540x1170 /sdcard/sw.mp4 & r=$!
sleep 1
tap 1005 2244 1; tap 459 2244 4
tap 724 2244 4
tap 540 2244 4
tap 354 2244 4
tap 540 2244 3
wait $r; adb pull /sdcard/sw.mp4 /tmp/shots/sw.mp4
shot a3-end
tap 724 2244 3; shot a4-film
tap 540 2244 3; shot a5
tap 354 2244 3; shot a6-music
