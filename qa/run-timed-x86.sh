#!/bin/bash
set -euo pipefail
adb shell getprop ro.product.cpu.abilist | tee android-qa-results/abi.txt
adb shell getprop ro.dalvik.vm.native.bridge | tee -a android-qa-results/abi.txt
curl -fLsS --retry 2 https://repo.maven.apache.org/maven2/dev/ffmpegkit-maintained/ffmpeg-kit-full/8.1.7/ffmpeg-kit-full-8.1.7.aar -o ffmpeg.aar
curl -fLsS --retry 2 https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/1.31.1/onnxruntime-android-1.31.1.aar -o ort.aar
curl -fLsS --retry 2 https://github.com/k2-fsa/sherpa-onnx/releases/download/v2.0.4/sherpa-onnx-static-link-onnxruntime-2.0.4.aar -o sherpa.aar
echo 'c3cbc81d498175fd2aa69ee2dfe7dafbf519052a96283c2568fe5b3b16618456  ffmpeg.aar'|sha256sum -c
echo 'd4d50660300ed2c4f38ffdfd5ab5bfa3a22f995f282dda24f42ea3ea55467b49  ort.aar'|sha256sum -c
echo '0a8a733aeec4da28f0a22375606ee1c7d8b9c7125babd707a9a0d4e3a3975087  sherpa.aar'|sha256sum -c
python3 - <<'PY'
import zipfile
with zipfile.ZipFile('release.apk') as src,zipfile.ZipFile('qa-unsigned.apk','w') as dst:
    for item in src.infolist():
        if not item.filename.startswith(('META-INF/','lib/')):dst.writestr(item,src.read(item))
    seen=set()
    for a in ('ffmpeg.aar','ort.aar','sherpa.aar'):
        with zipfile.ZipFile(a) as z:
            for n in z.namelist():
                if n.startswith('jni/x86_64/') and n.endswith('.so'):
                    name=n.replace('jni/','lib/',1)
                    if name not in seen:dst.writestr(name,z.read(n),compress_type=zipfile.ZIP_DEFLATED);seen.add(name)
    assert any(i.endswith('libffmpegkit.so') for i in seen)
PY
BT=$(find "$ANDROID_HOME/build-tools" -type f -name apksigner | sort -V | tail -1 | xargs dirname)
keytool -genkeypair -keystore qa.jks -storepass android -keypass android -alias qa -keyalg RSA -keysize 2048 -validity 1 -dname 'CN=CI test only' -noprompt
"$BT/zipalign" -f 4 qa-unsigned.apk qa-aligned.apk
"$BT/apksigner" sign --ks qa.jks --ks-pass pass:android --key-pass pass:android --out qa-x86.apk qa-aligned.apk
echo 'TEST ONLY: exact release bytecode/assets, native x86_64 FFmpeg, ORT, Sherpa; Llama native omitted' | tee android-qa-results/mode.txt
adb install --abi x86_64 qa-x86.apk
python3 qa/android_timed.py
python3 - <<'PY'
import json,subprocess as s,pathlib,re
p=pathlib.Path('android-qa-results')
def info(f):
    d=json.loads(s.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(f)]));(p/(f.stem+'-probe.json')).write_text(json.dumps(d,indent=2));return d
for name in ('selectable.mp4','burned.mp4','narration.wav'):
    f=p/name;d=info(f);dur=float(d['format']['duration']);types={x['codec_type'] for x in d['streams']}
    assert abs(dur-15)<.1,(name,dur)
    assert 'audio' in types
    if name.endswith('.mp4'): assert 'video' in types
    if name=='selectable.mp4': assert 'subtitle' in types
    s.run(['ffmpeg','-v','error','-i',str(f),'-f','null','-'],check=True);print(name,dur,types)
cues=re.findall(r'(\d\d:\d\d:\d\d,\d\d\d) --> (\d\d:\d\d:\d\d,\d\d\d)',(p/'narration.srt').read_text());assert cues
def ts(t):
    h,m,s=t.replace(',','.').split(':');return int(h)*3600+int(m)*60+float(s)
assert all(0<=ts(a)<ts(b)<=15.001 for a,b in cues)
assert all(ts(cues[i][1])<=ts(cues[i+1][0]) for i in range(len(cues)-1))
print('PASS: 15s actual WAV, selectable and burned MP4, valid nonoverlapping SRT cues',len(cues))
PY
