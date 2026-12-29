#!/bin/bash
set -euo pipefail
adb shell getprop ro.product.cpu.abilist | tee android-qa-results/abi.txt
adb shell getprop ro.dalvik.vm.native.bridge | tee -a android-qa-results/abi.txt
adb install --abi arm64-v8a release.apk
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
