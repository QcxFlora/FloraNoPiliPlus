"""Apply the phone-specific Android code to a generated Flutter scaffold."""

import argparse
from pathlib import Path
import re
from shutil import copyfile
from xml.etree import ElementTree as ET

ANDROID_URI = 'http://schemas.android.com/apk/res/android'
ANDROID = '{' + ANDROID_URI + '}'
PACKAGE = 'com.qcxflora.flora_phone'
SERVICE = '.PairingKeepAliveService'
WEBKIT = '    implementation("androidx.webkit:webkit:1.14.0")'
ARM_ABIS = '''
        // Match the two Flutter runtimes shipped by the phone APK.
        ndk {
            abiFilters.clear()
            abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a"))
        }'''
PERMISSIONS = (
    'INTERNET',
    'FOREGROUND_SERVICE',
    'FOREGROUND_SERVICE_CONNECTED_DEVICE',
    'FOREGROUND_SERVICE_MEDIA_PLAYBACK',
    'WAKE_LOCK',
    'CHANGE_NETWORK_STATE',
    'POST_NOTIFICATIONS',
)


def apply_overlay(phone: Path) -> None:
    app = phone / 'android/app'
    gradle = app / 'build.gradle.kts'
    source = app / 'src/main'
    path = source / 'AndroidManifest.xml'
    classes = source / 'kotlin' / Path(*PACKAGE.split('.'))
    overlay = phone / 'android-overlay'
    kotlin_files = [overlay / name for name in (
        'MainActivity.kt', 'PairingKeepAliveService.kt', 'VideoViewFactory.kt',
    )]
    for file in kotlin_files:
        if not file.is_file():
            raise ValueError(f'Missing phone Android overlay file: {file.name}')

    build = gradle.read_text(encoding='utf-8')
    application_id = re.search(r'(?m)^        applicationId\s*=\s*"' + re.escape(PACKAGE) + r'"[ \t]*$', build)
    if application_id is None:
        raise ValueError(f'Generate the Android scaffold with application ID {PACKAGE}')
    if ARM_ABIS not in build:
        build = build[:application_id.end()] + ARM_ABIS + build[application_id.end():]
    # Local playback is owned by PairingKeepAliveService; the WebView player and
    # its webkit dependency are no longer used. Remove only the exact injected
    # line so any other dependencies in the scaffold are preserved.
    build = re.sub(r'(?m)^' + re.escape(WEBKIT) + r'(?:\r?\n|$)', '', build)

    ET.register_namespace('android', ANDROID_URI)
    tree = ET.parse(path, parser=ET.XMLParser(target=ET.TreeBuilder(insert_comments=True)))
    manifest = tree.getroot()
    application = manifest.find('application')
    if application is None:
        raise ValueError('Scaffold has no application element')
    application.set(ANDROID + 'usesCleartextTraffic', 'true')
    for permission in PERMISSIONS:
        name = 'android.permission.' + permission
        if not any(item.get(ANDROID + 'name') == name for item in manifest.findall('uses-permission')):
            manifest.insert(0, ET.Element('uses-permission', {ANDROID + 'name': name}))

    service = next((item for item in application.findall('service')
                    if item.get(ANDROID + 'name') == SERVICE), None)
    if service is None:
        service = ET.SubElement(application, 'service', {ANDROID + 'name': SERVICE})
    service.set(ANDROID + 'exported', 'false')
    service.set(ANDROID + 'foregroundServiceType', 'connectedDevice|mediaPlayback')

    ET.indent(tree, space='    ')
    tree.write(path, encoding='utf-8', xml_declaration=True)
    gradle.write_text(build, encoding='utf-8')
    classes.mkdir(parents=True, exist_ok=True)
    for file in kotlin_files:
        copyfile(file, classes / file.name)
    print(f'Applied Android overlay to {PACKAGE}')


if __name__ == '__main__':
    default = Path(__file__).resolve().parents[1] / 'phone'
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--phone-dir', type=Path, default=default)
    apply_overlay(parser.parse_args().phone_dir)
