#!/usr/bin/env bash
# Ouvre l'APK dans le telephone virtuel et garde des images. Usage : essai-android.sh fichier.apk
set -uo pipefail
P=com.aidorix.app; mkdir -p images
adb install -r "$1" || exit 1
echo "== Autorisations"; adb shell dumpsys package $P | sed -n '/requested permissions/,/install permissions/p'
echo "== Services et recepteurs"; "$ANDROID_HOME"/build-tools/$(ls "$ANDROID_HOME/build-tools" | tail -1)/aapt2 dump xmltree --file AndroidManifest.xml "$1" | grep -A3 -E 'E: (service|receiver)' | grep name || echo aucun
adb logcat -c
adb shell am start -W -n $P/com.carriez.flutter_hbb.MainActivity
vue() { sleep "$2"; adb exec-out screencap -p > "images/$1.png"; }
read -r L H < <(adb shell wm size | tail -1 | grep -o '[0-9]*x[0-9]*' | tr x ' ')
vue 1-accueil 25
adb shell input tap $((L * 3 / 4)) $((H - H * 6 / 100)); vue 2-reglages 5
adb shell input swipe $((L / 2)) $((H * 3 / 4)) $((L / 2)) $((H / 6)) 300; vue 3-reglages 3
for _ in 1 2 3 4 5; do adb shell input swipe $((L / 2)) $((H * 3 / 4)) $((L / 2)) $((H / 6)) 200; done; vue 4-apropos 3
for _ in 1 2 3 4 5 6 7; do adb shell input swipe $((L / 2)) $((H / 3)) $((L / 2)) $((H * 4 / 5)) 200; done; sleep 2
adb shell input tap $((L / 2)) $((H * 24 / 100)); vue 5-connexion 5
adb shell input tap $((L * 82 / 100)) $((H * 115 / 1000)); sleep 2; adb shell input keyevent BACK; sleep 1; adb shell input tap $((L / 4)) $((H - H * 6 / 100)); sleep 2
adb shell input tap $((L / 3)) $((H * 17 / 100)); sleep 2; adb shell input text 123456789; vue 6-identifiant 3
adb shell input keyevent ENTER; vue 7-appel 15
echo "== Vivant : $(adb shell pidof $P)"
adb logcat -d | grep -E 'FATAL|UnsatisfiedLink|flutter *:' | tail -60
[ -n "$(adb shell pidof $P)" ] && ! adb logcat -d | grep -q "FATAL EXCEPTION"
