#!/bin/bash
set -euo pipefail
BT=$(find "$ANDROID_HOME/build-tools" -type f -name apksigner | sort -V | tail -1 | xargs dirname)
SDK="$ANDROID_HOME/platforms/android-35/android.jar"
if [ ! -f "$SDK" ]; then sdkmanager "platforms;android-35"; fi
curl -fsSL --retry 2 https://repo.maven.apache.org/maven2/com/arthenica/smart-exception-java/0.2.1/smart-exception-java-0.2.1.jar -o smart.jar
curl -fsSL --retry 2 https://repo.maven.apache.org/maven2/com/arthenica/smart-exception-common/0.2.1/smart-exception-common-0.2.1.jar -o common.jar
echo '5b96aaa5f191dedbef72fb0c38f1a2b01807920afc0d92a75a2acd6e0cc7703c  smart.jar'|sha256sum -c
echo '1cad0fb4dfa01755a014331b5ed199281d2c3fab5aca5c9d7abd0b41d0ec3f7b  common.jar'|sha256sum -c
mkdir -p probe-dex deps-dex probe-classes
"$BT/d8" --min-api 24 --lib "$SDK" --output deps-dex smart.jar common.jar
keytool -genkeypair -keystore qa.jks -storepass android -keypass android -alias qa -keyalg RSA -keysize 2048 -validity 1 -dname 'CN=CI diagnostic only' -noprompt
cat > Probe.java <<'JAVA'
package qa.atom;
import android.app.Instrumentation;
import android.app.Activity;
import android.os.Bundle;
import java.io.*;
public class Probe extends Instrumentation {
 public void onCreate(Bundle args){super.onCreate(args);start();}
 public void onStart(){Bundle b=new Bundle();StringWriter sw=new StringWriter();try{
  ClassLoader loader=getTargetContext().getClassLoader();
  Class<?> kit=Class.forName("com.arthenica.ffmpegkit.FFmpegKit",true,loader);
  Object result=kit.getMethod("executeWithArguments",String[].class).invoke(null,(Object)new String[]{"-version"});
  Object code=result.getClass().getMethod("getReturnCode").invoke(result);
  String extra="";
  try{Class.forName("dev.amkyaw.nara.core.Numbers",true,loader);extra="\nNARA_NUMBERS_INIT_PASS";}catch(Throwable e){StringWriter ew=new StringWriter();e.printStackTrace(new PrintWriter(ew));extra="\nNARA_NUMBERS_INIT_FAIL\n"+ew;}
  b.putString("stream","FFMPEG_PROBE_PASS "+code+"\n"+extra);finish(Activity.RESULT_OK,b);
 }catch(Throwable t){t.printStackTrace(new PrintWriter(sw));b.putString("stream","FFMPEG_PROBE_FAIL\n"+sw.toString());finish(Activity.RESULT_CANCELED,b);}}
}
JAVA
cat > probe-manifest.xml <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="qa.atom"><uses-sdk android:minSdkVersion="24" android:targetSdkVersion="35"/><application android:label="QA probe" /><instrumentation android:name=".Probe" android:targetPackage="com.atom.creator"/></manifest>
XML
javac -source 8 -target 8 -cp "$SDK" -d probe-classes Probe.java
"$BT/d8" --min-api 24 --lib "$SDK" --output probe-dex $(find probe-classes -name '*.class')
"$BT/aapt2" link --manifest probe-manifest.xml -I "$SDK" -o probe-base.apk
python3 - <<'PY'
import zipfile, re
with zipfile.ZipFile('probe-base.apk','a') as z:z.write('probe-dex/classes.dex','classes.dex')
for name,with_deps in [('baseline',False),('patched',True)]:
    with zipfile.ZipFile('release.apk') as src,zipfile.ZipFile(name+'-unsigned.apk','w') as dst:
        for item in src.infolist():
            if not item.filename.startswith('META-INF/'):dst.writestr(item,src.read(item))
        if with_deps:
            nums=[int(re.search(r'\d+',x).group()) if re.search(r'\d+',x) else 1 for x in src.namelist() if re.fullmatch(r'classes\d*\.dex',x)]
            dst.write('deps-dex/classes.dex',f'classes{max(nums)+1}.dex')
PY
sign(){ "$BT/zipalign" -f 4 "$1" "$2-aligned.apk";"$BT/apksigner" sign --ks qa.jks --ks-pass pass:android --key-pass pass:android --out "$2.apk" "$2-aligned.apk"; }
sign probe-base.apk probe
sign baseline-unsigned.apk baseline
sign patched-unsigned.apk patched
adb install --abi arm64-v8a baseline.apk
adb install probe.apk
adb shell am instrument -w qa.atom/.Probe | tee android-qa-results/ffmpeg-baseline.txt
adb uninstall com.atom.creator
adb install --abi arm64-v8a patched.apk
adb logcat -c
adb shell am instrument -w qa.atom/.Probe | tee android-qa-results/ffmpeg-patched.txt
adb logcat -d -t 2200 > android-qa-results/arm-patched-logcat.txt
if ! grep FFMPEG_PROBE_PASS android-qa-results/ffmpeg-patched.txt; then
  echo 'ARM64 translated FFmpeg failed; testing native x86_64 ABI, not claiming physical ARM64 run' 
  grep -E 'Fatal signal|FATAL EXCEPTION|Abort message|backtrace|linker|UnsatisfiedLinkError' android-qa-results/arm-patched-logcat.txt | tail -45 || true
  curl -fLsS --retry 2 https://repo.maven.apache.org/maven2/dev/ffmpegkit-maintained/ffmpeg-kit-full/8.1.7/ffmpeg-kit-full-8.1.7.aar -o ffmpeg.aar
  curl -fLsS --retry 2 https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/1.31.1/onnxruntime-android-1.31.1.aar -o ort.aar
  curl -fLsS --retry 2 https://github.com/k2-fsa/sherpa-onnx/releases/download/v2.0.4/sherpa-onnx-static-link-onnxruntime-2.0.4.aar -o sherpa.aar
  echo 'c3cbc81d498175fd2aa69ee2dfe7dafbf519052a96283c2568fe5b3b16618456  ffmpeg.aar'|sha256sum -c
  echo 'd4d50660300ed2c4f38ffdfd5ab5bfa3a22f995f282dda24f42ea3ea55467b49  ort.aar'|sha256sum -c
  echo '0a8a733aeec4da28f0a22375606ee1c7d8b9c7125babd707a9a0d4e3a3975087  sherpa.aar'|sha256sum -c
  python3 - <<'PY'
import zipfile
with zipfile.ZipFile('patched-unsigned.apk') as src,zipfile.ZipFile('native-unsigned.apk','w') as dst:
    for item in src.infolist():
        if not item.filename.startswith('lib/'):dst.writestr(item,src.read(item))
    seen=set()
    for a in ('ffmpeg.aar','ort.aar','sherpa.aar'):
        with zipfile.ZipFile(a) as z:
            for n in z.namelist():
                if n.startswith('jni/x86_64/') and n.endswith('.so'):
                    name=n.replace('jni/','lib/',1)
                    if name not in seen:dst.writestr(name,z.read(n),compress_type=zipfile.ZIP_DEFLATED);seen.add(name)
    assert any(i.endswith('libffmpegkit.so') for i in seen)
PY
  sign native-unsigned.apk native
  adb uninstall com.atom.creator
  adb install --abi x86_64 native.apk
  adb logcat -c
  adb shell am instrument -w qa.atom/.Probe | tee android-qa-results/ffmpeg-native.txt
  adb logcat -d -t 2200 > android-qa-results/x86-patched-logcat.txt
  grep FFMPEG_PROBE_PASS android-qa-results/ffmpeg-native.txt
  echo 'x86_64 test-only build from released code' | tee android-qa-results/mode.txt
fi
adb shell am force-stop com.atom.creator
echo "Linkage-only diagnosis completed"
