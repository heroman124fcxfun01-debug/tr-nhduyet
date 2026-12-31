#!/usr/bin/env bash
set -x
mkdir -p /tmp/shots
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules
sudo udevadm control --reload-rules; sudo udevadm trigger --name-match=kvm
SDK="${ANDROID_HOME:-$ANDROID_SDK_ROOT}"
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"
IMG="system-images;android-35;google_apis;x86_64"
yes | sdkmanager --licenses >/dev/null
sdkmanager "emulator" "platform-tools" "$IMG" >/dev/null
echo no | avdmanager create avd -n t -k "$IMG" --force
CFG=$(find "$HOME" -path '*t.avd/config.ini' | head -1)
printf 'hw.lcd.width=1080\nhw.lcd.height=2340\nhw.lcd.density=420\nhw.ramSize=4096\ndisk.dataPartition.size=4G\n' >> "$CFG"
export ANDROID_AVD_HOME=$(dirname $(dirname "$CFG"))
emulator -avd t -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -cores 4 -memory 4096 -no-snapshot > /tmp/shots/emulator.log 2>&1 &
adb wait-for-device
for i in $(seq 1 90); do [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 5; done
adb root; sleep 3; adb wait-for-device
APK=$(find build/app/outputs -name '*.apk' | head -1)
adb install -r -g "$APK"
# Gieo sẵn một phim trong tủ để bấm thử trang phim.
P=com.cubix.cubix
D=/data/data/$P/app_flutter/macro
NOW=$(date +%s)000
echo "{\"items\":[{\"extId\":\"khong_co\",\"url\":\"https://example.com/phim\",\"title\":\"Phim thử\",\"cover\":\"http://10.0.2.2:8000/cover.jpg\",\"favorite\":true,\"watching\":true,\"episodeCount\":12,\"addedAt\":$NOW,\"openedAt\":$NOW},{\"extId\":\"khong_co\",\"url\":\"https://example.com/b\",\"title\":\"Đấu Phá Thương Khung\",\"watching\":true,\"episodeIndex\":4,\"episodeCount\":20,\"addedAt\":$NOW,\"openedAt\":1},{\"extId\":\"khong_co\",\"url\":\"https://example.com/c\",\"title\":\"Tiên Nghịch\",\"favorite\":true,\"addedAt\":$NOW}]}" > /tmp/shelf.json
adb shell mkdir -p $D
adb push /tmp/shelf.json $D/shelf.json
adb shell mkdir -p $D/khong_co $D/toc_cache
echo '{"id":"khong_co","name":"Nguon thu","version":1,"source":"https://example.com","type":"movie","scripts":{"chap":"chap.js"},"zipUrl":""}' > /tmp/meta.json
adb push /tmp/meta.json $D/khong_co/meta.json
# Thêm hai nguồn giả và xem Nguồn kiểu lưới bìa.
sed -i 's/^{"items"/{"mineView":1,"items"/' /tmp/shelf.json; adb push /tmp/shelf.json $D/shelf.json
for n in 2 3; do adb shell mkdir -p $D/gia$n; echo "{\"id\":\"gia$n\",\"name\":\"Nguon $n\",\"version\":1,\"source\":\"https://example.com\",\"type\":\"movie\",\"scripts\":{},\"zipUrl\":\"\"}" > /tmp/m$n.json; adb push /tmp/m$n.json $D/gia$n/meta.json; done
# Nguồn giả: mỗi tập trỏ tới một trang phim thử chạy ngay trên máy CI.
printf 'function execute(url) { return Response.success("http://10.0.2.2:8000/embed.html?e=" + url.split("/").pop()); }\n' > /tmp/chap.js
adb shell mkdir -p $D/khong_co/src
adb push /tmp/chap.js $D/khong_co/src/chap.js
python3 -c 'import json;print(json.dumps({"key":"khong_co|https://example.com/phim","eps":[[str(i),"https://example.com/%d"%i] for i in range(1,13)]}))' > /tmp/toc.json
adb push /tmp/toc.json $D/toc_cache/a2hvbmdfY298aHR0cHM6Ly9leGFtcGxlLmNvbS9waGlt.json
OWN=$(adb shell stat -c %U /data/data/$P | tr -d '\r')
adb shell chown -R $OWN:$OWN /data/data/$P/app_flutter
# Giao diện sáng như máy người dùng.
printf "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n    <long name=\"flutter.as_theme\" value=\"1\" />\n    <boolean name=\"flutter.as_rotate\" value=\"false\" />\n    <string name=\"flutter.yt_last_id\">jNQXAC9IVRw</string>\n    <string name=\"flutter.yt_last_t\">Me at the zoo</string>\n    <string name=\"flutter.yt_lib_v1\">[{\"name\":\"Xem sau\",\"items\":[{\"id\":\"jNQXAC9IVRw\",\"title\":\"Me at the zoo\"},{\"id\":\"dQw4w9WgXcQ\",\"title\":\"Video thu\"}],\"pl\":\"\"},{\"name\":\"Nhac hay\",\"items\":[{\"id\":\"kJQP7kiw5Fk\",\"title\":\"Bai mot\"},{\"id\":\"9bZkp7q19f0\",\"title\":\"Bai hai\"},{\"id\":\"JGwWNGJdvx8\",\"title\":\"Bai ba\"},{\"id\":\"OPf0YbXqDm0\",\"title\":\"Bai bon\"}],\"pl\":\"\"},{\"name\":\"Hoc tap\",\"items\":[{\"id\":\"M7lc1UVf-VE\",\"title\":\"Bai hoc\"}],\"pl\":\"\"}]</string>\n    <long name=\"flutter.yt_vmode\" value=\"1\" />\n    <long name=\"flutter.yt_imode\" value=\"0\" />\n</map>\n" > /tmp/prefs.xml
adb shell mkdir -p /data/data/$P/shared_prefs
adb push /tmp/prefs.xml /data/data/$P/shared_prefs/FlutterSharedPreferences.xml
adb shell chown -R $OWN:$OWN /data/data/$P/shared_prefs
adb shell restorecon -R /data/data/$P
adb logcat -c
python3 -m http.server 8000 --directory tool/emu_media > /tmp/shots/http.log 2>&1 &
"$SDK/platform-tools/adb" logcat > /tmp/logcat.txt &
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
shot() { timeout 30 adb exec-out screencap -p > /tmp/shots/$1.png; echo "$(date +%T) $1" >> /tmp/shots/steps.txt; }
adb() { timeout 60 "$SDK/platform-tools/adb" "$@"; }
source tool/emu_steps.sh
adb devices > /tmp/shots/devices.txt 2>&1
grep -nE 'CW |chromium.*CONSOLE' /tmp/logcat.txt | cut -c1-300 | head -200 > /tmp/shots/cw.txt
grep -nE "flutter *:|E/flutter|Exception|══|FATAL|AndroidRuntime" /tmp/logcat.txt | head -400 > /tmp/shots/errors.txt
adb emu kill || true
