import shutil, os

base = '/home/roarax/karachisafar'
res = f'{base}/mobile-app/android/app/src/main/res'
gen = f'{base}/generated_icons'

shutil.copy(f'{gen}/ic_launcher_512.png', f'{res}/ic_launcher.png')
for d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']:
    shutil.copy(f'{gen}/ic_launcher_{d}.png', f'{res}/mipmap-{d}/ic_launcher.png')
    shutil.copy(f'{gen}/ic_launcher_foreground_{d}.png', f'{res}/drawable-{d}/ic_launcher_foreground.png')

os.makedirs(f'{base}/mobile-app/assets', exist_ok=True)
shutil.copy(f'{gen}/ic_launcher_512.png', f'{base}/mobile-app/assets/bus_logo.png')
shutil.copy(f'{gen}/ic_launcher_512.png', f'{base}/public/bus_logo.png')
print('Successfully placed all bus logo icons!')
