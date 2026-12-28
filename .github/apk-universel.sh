#!/usr/bin/env bash
# Reunit la version 64 bits et la version 32 bits d'une application en un seul APK, pour telephones, box et Fire Stick.
# Usage : apk-universel.sh arm64.apk armv7.apk sortie.apk   (cle : $CLE, sinon une cle d'essai)
set -euo pipefail
B=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1); T=$(mktemp -d)
python3 -I - "$1" "$2" "$T/u.apk" <<'P'
import sys, zipfile
a, b = zipfile.ZipFile(sys.argv[1]), zipfile.ZipFile(sys.argv[2])
sig = lambda n: n.startswith('META-INF/') and n.upper().endswith(('.SF', '.RSA', '.DSA', '.EC', 'MANIFEST.MF'))
code = lambda z: {i.filename: i.CRC for i in z.infolist() if i.filename.endswith('.dex') or i.filename.startswith('assets/')}
if code(a) != code(b):
    d = {n for n in code(a).keys() | code(b).keys() if code(a).get(n) != code(b).get(n)}
    sys.exit('Les deux versions ne viennent pas du meme code : %s' % sorted(d)[:8])
with zipfile.ZipFile(sys.argv[3], 'w') as o:
    for z, garder in ((a, lambda n: not sig(n)), (b, lambda n: n.startswith('lib/'))):
        for i in z.infolist():
            if garder(i.filename):
                o.writestr(i, z.read(i), compress_type=i.compress_type)
P
"$B/zipalign" -f -P 16 4 "$T/u.apk" "$T/v.apk"
C=${CLE:-$HOME/.android/debug.keystore}
[ -f "$C" ] || { mkdir -p "$(dirname "$C")"; keytool -genkeypair -keystore "$C" -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10950 -dname "CN=Android Debug,O=Android,C=US" 2>/dev/null; }
"$B/apksigner" sign --ks "$C" --ks-pass pass:android --min-sdk-version 22 --out "$3" "$T/v.apk"
"$B/apksigner" verify --min-sdk-version 22 -v "$3" | head -4; "$B/zipalign" -c -P 16 4 "$3" && echo "aligne"
"$B/aapt2" dump badging "$3" | grep -E '^package|native-code'
