tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45
adb shell screenrecord --time-limit 45 --bit-rate 6000000 /sdcard/dock.mp4 & r=$!
sleep 2
tap 168 2244 7; shot y1-youtube
tap 1005 2244 2; shot y2-mo-dock
tap 354 2244 4; shot m1-music
tap 1005 2244 2; shot m2-mo-dock
tap 168 2244 4; shot y3-youtube
tap 1005 2244 2
tap 354 2244 3
tap 1005 2244 2
tap 540 2244 4; shot h1-home
wait $r
adb pull /sdcard/dock.mp4 /tmp/shots/dock.mp4
adb shell screenrecord --time-limit 15 --bit-rate 6000000 /sdcard/film.mp4 & r=$!
sleep 2
tap 900 1275 8; shot f1-phim
wait $r
adb pull /sdcard/film.mp4 /tmp/shots/film.mp4
