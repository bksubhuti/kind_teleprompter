import zipfile
import subprocess
import tempfile
import shutil
import os

aab = 'build/app/outputs/bundle/release/app-release.aab'
readelf = os.path.expanduser('~/Library/Android/sdk/ndk/28.2.13676358/toolchains/llvm/prebuilt/darwin-x86_64/bin/llvm-readelf')

tmp = tempfile.mkdtemp(dir='build')
try:
    with zipfile.ZipFile(aab) as z:
        for f in z.namelist():
            if 'arm64-v8a/libjnidispatch.so' in f:
                z.extract(f, tmp)
                path = os.path.join(tmp, f)
                print("Original libjnidispatch.so headers:")
                print(subprocess.check_output([readelf, '-l', path]).decode('utf-8'))
finally:
    shutil.rmtree(tmp)
