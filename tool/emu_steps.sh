tap(){ adb shell input tap $1 $2; sleep ${3:-2}; }
# bấm vào phần tử có chữ / mô tả khớp $1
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
sleep 45; shot a1-home
tap 1005 135 4
find_tap "giao diện chung"
for i in 1 2 3 4 5 6 7 8; do adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml | grep -q "file txt" && break; adb shell input swipe 540 1700 540 1000 300; sleep 2; done
shot a2-settings
find_tap "file txt"; sleep 3; shot a3-save
find_tap "^ *(save|lưu) *$"; sleep 4; shot a4-done
adb shell ls /sdcard/Download/
adb shell 'cat /sdcard/Download/danh-sach-phim*.txt' > /tmp/shots/danh-sach.txt
