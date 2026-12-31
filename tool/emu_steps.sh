sleep 30
start(){ adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 >/dev/null; }
tap(){ adb shell input tap $1 $2; }
dump(){ adb shell rm -f /sdcard/u.xml; rm -f /tmp/u.xml; adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null; }
tapdesc(){ xy=""; for i in 1 2 3; do dump || true; xy=$(python3 tool/tap.py "$1" 2>/dev/null || true); [ -n "$xy" ] && break; sleep 4; done; echo "$1 -> $xy" >> /tmp/shots/steps.txt; [ -n "$xy" ] && adb shell input tap $xy; sleep ${2:-5}; }
listui(){ dump || true; python3 -c 'import xml.etree.ElementTree as E;[print(e.get("bounds"),(e.get("content-desc") or e.get("text")).replace("\n"," | ")[:110]) for e in E.parse("/tmp/u.xml").iter("node") if (e.get("content-desc") or e.get("text"))]' > /tmp/shots/$1.ui.txt || true; }
tapedit(){ dump || true; xy=$(python3 -c 'import xml.etree.ElementTree as E,re
for e in E.parse("/tmp/u.xml").iter("node"):
    if e.get("class")=="android.widget.EditText":
        a,b,c,d=map(int,re.findall("[0-9]+",e.get("bounds"))); print((a+c)//2,(b+d)//2); break' 2>/dev/null || true); echo "edit -> $xy" >> /tmp/shots/steps.txt; [ -n "$xy" ] && adb shell input tap $xy; sleep ${1:-4}; }
adb shell wm density 462
adb shell settings put secure immersive_mode_confirmations confirmed
start; sleep 25
tap 320 2160; sleep 12; shot 07-music; listui 07
tap 400 155; sleep 6; shot 08-music-tim; listui 08
tapedit 4; adb shell input text 'nhac%stre'; sleep 3; adb shell input keyevent 66; sleep 20; shot 09-music-ketqua; listui 09
tapdesc 'Bộ lọc tìm kiếm' 4; shot 10-music-bang; listui 10
tapdesc '^Tháng này' 2; tapdesc '^Áp dụng' 20; shot 11-music-thang; listui 11
tapdesc 'Bộ lọc tìm kiếm' 4; tapdesc '^Danh sách phát' 2; tapdesc '^Áp dụng' 20; shot 12-music-ds; listui 12
adb logcat -d > /tmp/logcat.txt
grep -nE "FATAL EXCEPTION|E/flutter|EXCEPTION CAUGHT|ANR in|overflowed" /tmp/logcat.txt | head -40 | cut -c1-220 > /tmp/shots/crash.txt
