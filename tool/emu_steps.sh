tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
find_tap(){
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  xy=$(python3 -c '
import re,sys
for n in re.findall(r"<node [^>]*>", open("/tmp/ui.xml",encoding="utf-8").read()):
    t=" ".join(re.findall(r"(?:text|content-desc)=\"([^\"]*)\"", n))
    if re.search(sys.argv[1], t, re.I):
        a=list(map(int,re.findall(r"\d+", re.search(r"bounds=\"([^\"]*)\"",n).group(1))))
        print((a[0]+a[2])//2,(a[1]+a[3])//2); break
' "$1")
  echo "find $1 -> $xy"; [ -n "$xy" ] && tap $xy 3
}
sleep 45
tap 900 1275 9; shot d1-phim
tap 951 186 4; shot d2-bang
tap 300 1568 1; tap 300 1883 1; shot d3-tich
tap 920 2222 4; shot d4-ok
adb shell input keyevent 4; sleep 4
tap 724 2244 5; shot d5-tuphim
tap 564 2096 4; shot d6-loc
tap 540 700 3
tap 540 2244 4
tap 908 2244 5; shot a1-settings
tap 540 570 5; shot a2-save
find_tap "^ *(save|lưu) *$"; sleep 4; shot a3-done
adb shell ls /sdcard/Download/
adb shell 'cat /sdcard/Download/danh-sach-phim*.txt' > /tmp/shots/danh-sach.txt
adb shell 'run-as com.example.cubix cat app_flutter/macro/shelf.json' > /tmp/shots/shelf.json 2>&1
adb shell 'find /sdcard /data/data -name shelf.json 2>/dev/null' | head -1 | while read p; do adb shell cat $p > /tmp/shots/shelf.json; done
