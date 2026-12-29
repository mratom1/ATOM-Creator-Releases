import subprocess as sp, time, re, xml.etree.ElementTree as ET, pathlib, sys
P=pathlib.Path('android-qa-results');P.mkdir(exist_ok=True)
def adb(*args,check=True):
    return sp.run(['adb',*args],check=check,stdout=sp.PIPE,stderr=sp.STDOUT,text=True).stdout
def shell(*args): return adb('shell',*args)
def tree():
    shell('uiautomator','dump','/sdcard/atom-ui.xml')
    raw=shell('cat','/sdcard/atom-ui.xml')
    root=ET.fromstring(raw[raw.index('<?xml'):])
    if any(n.get('text')=='Viewing full screen' for n in root.iter('node')):
        for n in root.iter('node'):
            if n.get('text')=='Got it':
                x=list(map(int,re.findall(r'\d+',n.get('bounds',''))))
                if len(x)==4: shell('input','tap',str((x[0]+x[2])//2),str((x[1]+x[3])//2));time.sleep(1);return tree()
    return root
def capture(name):
    try:
        (P/(name+'.xml')).write_text(ET.tostring(tree(),encoding='unicode'))
        with (P/(name+'.png')).open('wb') as f: sp.run(['adb','exec-out','screencap','-p'],stdout=f,check=True)
    except Exception as e: print('capture failed',e,flush=True)
def find(text,exact=True):
    nodes=list(tree().iter('node'))
    for field in ['text','content-desc']:
        for item in nodes:
            val=item.get(field,'')
            if (val.casefold()==text.casefold() if exact else text.casefold() in val.casefold()) and val:
                x=list(map(int,re.findall(r'\d+',item.get('bounds',''))))
                if len(x)==4 and x[2]>x[0] and x[3]>x[1]:return ((x[0]+x[2])//2,(x[1]+x[3])//2)
    return None
def tap(text,exact=True,scroll=False):
    for i in range(12):
        pos=find(text,exact)
        if pos: print('Tap',text,pos,flush=True);shell('input','tap',str(pos[0]),str(pos[1]));time.sleep(.7);return
        if scroll:shell('input','swipe','260','760','260','270','350')
        else:time.sleep(1)
    capture('missing-'+re.sub('[^a-zA-Z0-9]+','-',text)[:45]);raise RuntimeError('Missing UI: '+text)
def wait(text,timeout=90):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        if find(text,False):print('Verified UI:',text,flush=True);return
        if find('Download failed',True) or find('Failed:',False):capture('operation-failed');raise RuntimeError('Operation failed')
        time.sleep(1)
    capture('timeout');raise RuntimeError('Timed out waiting for '+text)
def start():
    shell('am','force-stop','com.atom.creator');shell('am','start','-n','com.atom.creator/.MainActivity');wait('ATOM Creator',30)
def swipe_top():
    for _ in range(3):shell('input','swipe','260','270','260','780','300')
def ensure_media():
    tap('Choose movie / clip',scroll=True)
    time.sleep(2)
    if not find('atom-qa-fixture.mp4'):
        # Android DocumentsUI may start in Recent or another directory.
        if find('Show roots',False):tap('Show roots',False)
        elif find('Open navigation drawer',False):tap('Open navigation drawer',False)
        elif find('Browse',True):tap('Browse')
        if find('Downloads',True): tap('Downloads')
    capture('picker-before-selection')
    if find('List view',False):tap('List view',False)
    elif find('Switch to list view',False):tap('Switch to list view',False)
    capture('picker-list')
    tap('atom-qa-fixture.mp4',True,scroll=True)
    time.sleep(2)
    if not find('Movie recap',False):
        capture('picker-post-selection')
        if find('Open',True):tap('Open')
        elif find('Select',True):tap('Select')
        else:
            shell('input','keyevent','4');time.sleep(1)
            # Preview thumbnail is distinct from the filename. Select the file itself using a long press, then Open.
            pos=find('atom-qa-fixture.mp4',True)
            if pos:
                shell('input','swipe',str(pos[0]),str(pos[1]),str(pos[0]),str(pos[1]),'800');time.sleep(1)
                capture('picker-long-press')
                if find('Open',True):tap('Open')
                elif find('Select',True):tap('Select')
                else:tap('atom-qa-fixture.mp4',True)
    wait('Movie recap',40);assert not find('No clip selected',True), 'movie selection not returned'
try:
    shell('wm','size','480x960');shell('wm','density','160')
    shell('mkdir','-p','/sdcard/Download')
    adb('push','atom-qa-fixture.mp4','/sdcard/Download/atom-qa-fixture.mp4')
    shell('am','broadcast','-a','android.intent.action.MEDIA_SCANNER_SCAN_FILE','-d','file:///sdcard/Download/atom-qa-fixture.mp4')
    start();capture('01-home');tap('Recap');wait('Movie recap');ensure_media();capture('02-selected')
    # Real in-app direct download (no injection or preloading).
    tap('AI recap draft from Myanmar dialogue',scroll=True);wait('Install offline model');tap('Download')
    wait('Model verified and ready',400);capture('03-asr-download-verified')
    swipe_top();tap('AI select shots from actual video frames',scroll=True);wait('Visual cut plan',400);capture('04-shot-plan')
    tap('Export AI-selected montage (silent)',scroll=True);wait('Saved AI-selected montage',180);capture('05-export')
    tap('Save latest export',scroll=True);wait('Save',30)
    # ACTION_CREATE_DOCUMENT defaults to a writable folder. explicitly choose Downloads if needed.
    if find('Show roots',False):
        tap('Show roots',False)
        if find('Downloads',True):tap('Downloads')
    elif find('Open navigation drawer',False):
        tap('Open navigation drawer',False)
        if find('Downloads',True):tap('Downloads')
    tap('Save',True);time.sleep(4)
    ls=shell('find','/sdcard/Download','/sdcard/Documents','-name','visual-recap-*.mp4')
    match=[x.strip() for x in ls.splitlines() if x.strip().endswith('.mp4')]
    if not match: raise RuntimeError('Export save not found: '+ls)
    adb('pull',match[0],str(P/'montage.mp4'));capture('06-saved')
    print('PASS: real Android app, actual ASR model direct download, offline visual shot inference, montage export and save',flush=True)
finally:
    capture('final-screen')
    (P/'logcat.txt').write_text(adb('logcat','-d','-t','2500',check=False))
