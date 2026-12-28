#!/usr/bin/env bash
# Se sert d'Aidorix Assistance avec les seules touches d'une telecommande, puis s'y connecte depuis un autre poste.
# Usage : essai-box.sh fichier.apk
set -uo pipefail
P=com.aidorix.assistance; A=com.carriez.flutter_hbb; mkdir -p images; echecs=0
verifier() { if [ "$2" = 1 ]; then echo "OK     $1"; else echo "ECHEC  $1"; echecs=$((echecs + 1)); fi; }
vue() { sleep "${2:-0}"; adb exec-out screencap -p > "images/$1.png"; }
touche() { for t in "$@"; do adb shell input keyevent "$t"; sleep 1; done; }
ecran() { for _ in 1 2 3 4; do adb shell rm -f /sdcard/e.xml; adb shell uiautomator dump /sdcard/e.xml >/dev/null 2>&1; adb exec-out cat /sdcard/e.xml > e.xml 2>/dev/null; grep -q '<node' e.xml && return; sleep 2; done; }
voit() { ecran; grep -qiE "$1" e.xml && echo 1 || echo 0; }
attendre() { for _ in $(seq "$2"); do [ "$(voit "$1")" = 1 ] && { echo 1; return; }; sleep 2; done; echo 0; }
cible() { python3 - "$1" <<'Y'
import re,sys,xml.etree.ElementTree as E
try: r=E.parse('e.xml').getroot()
except Exception: sys.exit(1)
def txt(n): return ' '.join(x.get('text','')+' '+x.get('content-desc','') for x in n.iter('node'))
for n in r.iter('node'):
    if n.get('focused')=='true' and n.get('clickable')=='true' and re.search(sys.argv[1],txt(n),re.I): print('FOCUS'); sys.exit()
for n in r.iter('node'):
    if n.get('clickable')=='true' and re.search(sys.argv[1],txt(n),re.I):
        a=list(map(int,re.findall(r'\d+',n.get('bounds')))); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit()
Y
}
# Va jusqu'au bouton avec les fleches et appuie sur OK. A defaut, le touche au doigt et le dit.
choisir() {
  for t in "" DPAD_RIGHT DPAD_DOWN DPAD_DOWN DPAD_RIGHT DPAD_RIGHT DPAD_DOWN DPAD_RIGHT; do
    [ -n "$t" ] && touche "$t"
    ecran; c=$(cible "$1")
    if [ "$c" = FOCUS ]; then touche DPAD_CENTER; echo "  '$1' : telecommande"; return 0; fi
  done
  [ -n "$c" ] && { adb shell input tap $c; echo "  '$1' : touche au doigt seulement"; sleep 1; return 0; }
  echo "  '$1' : introuvable"; return 1
}

for _ in $(seq 40); do adb shell dumpsys package android >/dev/null 2>&1 && adb shell cmd package list packages 2>/dev/null | grep -q settings && break; sleep 5; done; sleep 15
adb install -r "$1" || { sleep 30; adb install -r "$1"; } || exit 1
adb root; adb wait-for-device; sleep 5; echo "compte adb : $(adb shell id -un) ; image $(adb shell getprop ro.build.type) ; su : $(adb shell su 0 id -un 2>&1)"
API=$(adb shell getprop ro.build.version.sdk | tr -d '\r'); echo "Android API $API"
echo "== Autorisations"; adb shell dumpsys package $P | sed -n '/requested permissions/,/install permissions/p'
verifier "visible dans l'accueil d'une TV" "$(adb shell cmd package resolve-activity --brief -c android.intent.category.LEANBACK_LAUNCHER -a android.intent.action.MAIN $P | grep -c "$P/" | head -1)"
adb logcat -c
adb shell am start -W -n $P/$A.MainActivity >/dev/null; sleep 20; vue 01-accueil
verifier "accueil en francais" "$(attendre 'marrer l.assistance|start assistance' 10)"
[ "$API" -ge 28 ] && adb shell am force-stop $P
# Connexion directe pour l'essai : aucun compte ni serveur necessaire.
F=$(adb shell "find /data/data/$P -name '*2.toml'" | tr -d '\r' | head -1); echo "reglages : ${F##*/}"
adb exec-out cat "$F" > c.toml; grep -q '^\[options\]' c.toml || printf '\n[options]\n' >> c.toml
sed -i "s/^\[options\]/[options]\ndirect-server = 'Y'/" c.toml; adb push c.toml /data/local/tmp/c.toml >/dev/null; adb shell "cat /data/local/tmp/c.toml > '$F'"
adb shell am start -W -n $P/$A.MainActivity >/dev/null; sleep 12
attendre 'marrer l.assistance|start assistance' 10 >/dev/null; choisir 'marrer l.assistance|start assistance'; vue 02-apres-demarrer 5
if [ "$(voit 'permission_allow|notifications')" = 1 ]; then choisir '^ *(autoriser|allow) *$'; vue 03-apres-notifications 4; fi
vue 04-demande-ecran 1
if [ "$(attendre 'capturer|com.android.systemui|share your screen|partager' 8)" = 1 ]; then choisir '^ *(commencer|start now|start|d.marrer|share screen|partager l.écran) *$'; fi
sleep 8; vue 05-identifiant
verifier "identifiant affiche" "$(attendre 'Donnez cet identifiant|Give this ID' 15)"
echo "  reseau : $(adb shell "ping -c1 -W3 189.105.40.237 | tail -2 | head -1; toybox nc -w 4 189.105.40.237 21116 </dev/null && echo port 21116 ouvert; date" 2>&1 | tr "\n" " ")"; sleep 15; vue 06-pret; verifier "enregistre sur le serveur" "$(attendre 'Gardez cet|Keep this' 15)"
choisir 'Autoriser le contr|Allow control'; vue 06b-explication 2; verifier "explication avant l'autorisation" "$(attendre 'AccessibilityService' 5)"; choisir 'accepte, ouvrir|agree, open'; vue 07-accessibilite 6
verifier "reglages d'accessibilite ouverts" "$(adb shell dumpsys activity activities | grep -iE 'ResumedActivity' | grep -ciE 'setting' | sed 's/[1-9].*/1/')"
trouve=0; for _ in $(seq 8); do [ "$(voit 'Aidorix Assistance.*(clickable|resource)|text="Aidorix Assistance"')" = 1 ] && grep -q settings e.xml && { trouve=1; break; }; adb shell input keyevent DPAD_DOWN DPAD_DOWN DPAD_DOWN; done
vue 07b-liste; verifier "Aidorix Assistance dans la liste d'accessibilite" $trouve
grep -oE 'text="[^"]+"' e.xml | tr '\n' ' '; echo
touche BACK; adb shell am force-stop com.android.tv.settings; adb shell am force-stop com.android.settings
adb shell am start -n $P/$A.MainActivity >/dev/null; sleep 4
echo "  options : $(adb shell "cat '$F'" | tr '\n' ' ')"; adb shell "netstat -ltn 2>/dev/null | grep 21118" || echo "  port 21118 ferme"

# Les images de production refusent le reglage de connexion directe : la connexion s'essaie sur les autres.
if [ -n "$F" ]; then
echo "== Connexion d'un poste"
adb forward tcp:21118 tcp:21118
Xvfb :7 -screen 0 1280x800x24 >/dev/null 2>&1 & export DISPLAY=:7 LIBGL_ALWAYS_SOFTWARE=1; sleep 2; openbox >/dev/null 2>&1 &
poste() { pkill -x rustdesk; sleep 2; rustdesk --connect 127.0.0.1:21118 > poste.log 2>&1 & sleep 3; }
photo() { sleep "${2:-0}"; import -window root "images/$1.png"; }
poste; verifier "demande affichee" "$(attendre 'veut voir et utiliser|wants to see' 25)"; vue 08-demande; photo 08-poste
touche DPAD_CENTER; sleep 3; vue 09-refuse; photo 09-poste-refuse
verifier "OK sans choisir refuse la demande" "$([ "$(voit 'est connect|is connected')" = 0 ] && voit 'Gardez cet|Keep this')"
poste; attendre 'veut voir et utiliser|wants to see' 25 >/dev/null
choisir 'accepter|^ *accept'; sleep 12; vue 10-connecte; photo 10-poste-connecte
verifier "connexion acceptee" "$(attendre 'est connect|is connected' 10)"
echo "== Controle"
adb shell settings put secure enabled_accessibility_services $P/$A.InputService; adb shell settings put secure accessibility_enabled 1; sleep 6
verifier "controle autorise" "$(adb shell dumpsys accessibility | grep -c 'InputService' | sed 's/[1-9].*/1/')"
adb shell am start -a android.settings.SETTINGS >/dev/null; sleep 5; vue 11-reglages
W=$(xdotool search --name '127.0.0.1' | tail -1); [ -n "$W" ] && xdotool windowactivate --sync "$W"; xdotool mousemove 640 450; sleep 2
foc() { ecran; python3 -c "
import xml.etree.ElementTree as E
print([ (n.get('bounds'),n.get('text')) for n in E.parse('e.xml').getroot().iter('node') if n.get('focused')=='true'][:1])"; }
a=$(foc); xdotool key Down; sleep 2; xdotool key Down; sleep 2; xdotool key Down; sleep 3; b=$(foc); echo "  $a -> $b"; vue 12-fleches; photo 12-poste-fleches
verifier "les fleches du poste deplacent la selection" "$([ "$a" != "$b" ] && echo 1 || echo 0)"
haut() { adb shell dumpsys activity activities | grep -iE 'ResumedActivity' | head -1; }
a=$(haut); xdotool key Return; sleep 5; b=$(haut); vue 13-entree; echo "  $a -> $b"
verifier "Entree ouvre l'element" "$([ "$a" != "$b" ] && echo 1 || echo 0)"
xdotool key Escape; sleep 4; b=$(haut); verifier "Echap revient" "$([ "$a" = "$b" ] && echo 1 || echo 0)"
xdotool mousemove 640 420 click 1; sleep 4; vue 14-clic; photo 14-poste-clic
adb shell am start -n $P/$A.MainActivity >/dev/null; sleep 4; choisir 'Couper la connexion|End the conn'; sleep 4; vue 15-coupe
verifier "la box coupe la connexion" "$(attendre 'Gardez cet|Keep this' 8)"
else echo "== Connexion non essayee sur cette image"; adb forward tcp:21118 tcp:21118; poste() { :; }; fi
choisir 'Arr.ter l.assistance|stop assistance'; vue 16-arrete 4; verifier "retour a l'accueil" "$(attendre 'marrer l.assistance|start assistance' 5)"
poste; sleep 12; verifier "plus personne ne peut demander apres l'arret" "$([ "$(voit 'veut voir|wants to')" = 0 ] && echo 1 || echo 0)"
pkill -x rustdesk
verifier "aucun plantage" "$([ -n "$(adb shell pidof $P)" ] && ! adb logcat -d | grep -A3 'FATAL EXCEPTION' | grep -q "$P" && echo 1 || echo 0)"
echo "== Plantages (toutes applications)"; adb logcat -d | grep -A6 "FATAL EXCEPTION" | cut -c1-200 | head -30
adb logcat -d | grep -E 'FATAL|UnsatisfiedLink|AndroidRuntime: |flutter *:|LOG_SERVICE|permissionRequest' | tail -60
echo "ECHECS : $echecs"; [ "$echecs" = 0 ]
