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
tap 1005 135 4; shot a0-menu
tap 540 1896 1; shot a0b
sleep 4; shot a0c
adb shell input keyevent 4; sleep 3
tap 908 2244 5; shot a1-settings
tap 540 570 5; shot a2-save
find_tap "^ *(save|lưu) *$"; sleep 4; shot a3-done
adb shell ls /sdcard/Download/
adb shell 'cat /sdcard/Download/danh-sach-phim*.txt' > /tmp/shots/danh-sach.txt
