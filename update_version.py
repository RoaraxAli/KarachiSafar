import json

path = '/home/roarax/karachisafar/mobile-app/android/app/build.gradle.kts'
with open(path, 'r') as f:
    c = f.read()
c = c.replace('versionCode = 17', 'versionCode = 18')
c = c.replace('versionName = "1.0.16"', 'versionName = "1.0.17"')
with open(path, 'w') as f:
    f.write(c)

vpath = '/home/roarax/karachisafar/public/version.json'
with open(vpath, 'r') as f:
    vdata = json.load(f)

vdata['version'] = '1.0.17'
vdata['buildNumber'] = '18'
vdata['apkUrl'] = 'http://20.15.201.126/apk/karachi-safar-universal.apk'
vdata['apkUrls'] = {
    'universal': 'http://20.15.201.126/apk/karachi-safar-universal.apk',
    'arm64-v8a': 'http://20.15.201.126/apk/karachi-safar-universal.apk',
    'armeabi-v7a': 'http://20.15.201.126/apk/karachi-safar-universal.apk',
    'x86_64': 'http://20.15.201.126/apk/karachi-safar-universal.apk',
}
vdata['releaseNotes'] = "Fixed route visualization: road-following sliced corridors with no scattered dots."

with open(vpath, 'w') as f:
    json.dump(vdata, f, indent=2)

print('Updated build.gradle.kts and version.json to v1.0.17 (build 18) for 20.15.201.126')
