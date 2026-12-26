tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45
adb shell screenrecord --time-limit 15 --bit-rate 6000000 /sdcard/film.mp4 & r=$!
sleep 2
tap 900 1275 8; shot f1-phim
wait $r
adb pull /sdcard/film.mp4 /tmp/shots/film.mp4
