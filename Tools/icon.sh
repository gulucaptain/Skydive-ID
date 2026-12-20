set -e
swift -module-cache-path cache Icon.swift
mkdir -p Voice.iconset
for n in 16 32 128 256 512;do sips -z $n $n Icon.png --out Voice.iconset/icon_${n}x${n}.png >/dev/null; sips -z $((n*2)) $((n*2)) Icon.png --out Voice.iconset/icon_${n}x${n}@2x.png >/dev/null;done
python3 - <<'PY'
import struct
def box(k,b):return k.encode()+struct.pack('>I',len(b)+8)+b
s=b''
for n,key,ret in zip([16,32,128,256,512],['icp4','icp5','ic07','ic08','ic09'],['ic11','ic12','ic13','ic14','ic10']):
 for k,r in [(key,''),(ret,'@2x')]:s+=box(k,open(f'Voice.iconset/icon_{n}x{n}{r}.png','rb').read())
open('Voice.icns','wb').write(box('icns',s))
PY
