tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
sleep 45
tap 908 2244 6; shot p0-settings
tap 540 560 3; shot p1-bam
sleep 40; shot p2-ketqua
