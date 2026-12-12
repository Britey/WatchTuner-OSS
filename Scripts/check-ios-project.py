#!/usr/bin/env python3
"""Linux-safe project/inventory checks. This is not an Xcode build or Swift typecheck."""
import argparse
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / 'WatchTunerIOS.xcodeproj'
HISTORICAL = {'PitchDetector.swift', 'HarmonicSpectrum.swift', 'VocalPeriodEstimator.swift'}


def parse_openstep(text):
    # Parse the actual checked-in object graph instead of testing generator strings.
    text = re.sub(r'/\*.*?\*/|//[^\n]*', '', text, flags=re.S)
    tokens = re.findall(r'"(?:\\.|[^"\\])*"|[{}()=;,]|[^\s{}()=;,]+', text)
    pos = 0

    def take(expected=None):
        nonlocal pos
        value = tokens[pos]
        pos += 1
        if expected is not None:
            assert value == expected, (value, expected)
        return value

    def value():
        if tokens[pos] == '{':
            take('{')
            result = {}
            while tokens[pos] != '}':
                key = take()
                assert key not in result, f'Duplicate object key {key}'
                take('=')
                result[key] = value()
                take(';')
            take('}')
            return result
        if tokens[pos] == '(':
            take('(')
            result = []
            while tokens[pos] != ')':
                result.append(value())
                if tokens[pos] != ')':
                    take(',')
            take(')')
            return result
        token = take()
        return json.loads(token) if token.startswith('"') else token

    result = value()
    assert pos == len(tokens), 'Unparsed project tokens'
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--swiftc', default=shutil.which('swiftc'))
    args = parser.parse_args()
    tracked = [PROJECT / 'project.pbxproj', PROJECT / 'xcshareddata/xcschemes/WatchTunerIOS.xcscheme']
    before = {p: p.read_bytes() for p in tracked}
    watch_files = list((ROOT / 'WatchTuner.xcodeproj').rglob('*')) + list((ROOT / 'App').rglob('*'))
    watch_hashes = {p: hashlib.sha256(p.read_bytes()).digest() for p in watch_files if p.is_file()}
    subprocess.run(['python3', str(ROOT / 'Scripts/generate-ios-project.py')], check=True)
    assert all(p.read_bytes() == data for p, data in before.items()), 'iOS project needs regeneration'
    assert all(hashlib.sha256(p.read_bytes()).digest() == digest for p, digest in watch_hashes.items()), 'iOS generator changed Watch files'
    project = parse_openstep(tracked[0].read_text())
    objects = project['objects']
    root = objects[project['rootObject']]
    assert root['isa'] == 'PBXProject'
    targets = {objects[key]['name']: key for key in root['targets']}
    assert len(root['targets']) == 2 and set(targets) == {'WatchTunerIOS', 'WatchTunerIOSUITests'}
    app_id, test_id = targets['WatchTunerIOS'], targets['WatchTunerIOSUITests']
    target, tests = objects[app_id], objects[test_id]
    assert target['productType'] == 'com.apple.product-type.application'
    assert tests['productType'] == 'com.apple.product-type.bundle.ui-testing'
    assert [objects[key]['target'] for key in tests['dependencies']] == [app_id]
    references = {key: obj for key, obj in objects.items() if obj['isa'] == 'PBXFileReference'}
    for reference in references.values():
        if reference['sourceTree'] == 'SOURCE_ROOT':
            assert (ROOT / reference['path']).exists(), f'Missing source/resource {reference["path"]}'

    def sources(build_target):
        phases = [objects[key] for key in build_target['buildPhases']]
        source_phase, = [phase for phase in phases if phase['isa'] == 'PBXSourcesBuildPhase']
        return [references[objects[key]['fileRef']]['path'] for key in source_phase['files']]

    actual = sources(target)
    dsp = [p for p in ROOT.glob('Sources/TunerDSP/*.swift') if p.name not in HISTORICAL]
    expected = sorted(str(p.relative_to(ROOT)) for p in [*ROOT.glob('IOS/*.swift'), *dsp])
    assert sorted(actual) == expected, 'Incomplete/duplicate iOS production source inventory'
    assert sources(tests) == ['IOSUITests/WatchTunerIOSUITests.swift']
    for build_target in (target, tests):
        configurations = objects[build_target['buildConfigurationList']]['buildConfigurations']
        assert sorted(objects[key]['name'] for key in configurations) == ['Debug', 'Release']
        for key in configurations:
            settings = objects[key]['buildSettings']
            assert settings['SUPPORTED_PLATFORMS'] == 'iphoneos iphonesimulator'
            assert settings['IPHONEOS_DEPLOYMENT_TARGET'] == '18.0'
            assert 'DEVELOPMENT_TEAM' not in settings
            if build_target is target:
                assert settings['INFOPLIST_FILE'] == 'IOS/Info.plist'
                assert settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] == '$(inherited) WATCHTUNER_APP'
            else:
                assert settings['TEST_TARGET_NAME'] == target['name']
    with (ROOT / 'IOS/Info.plist').open('rb') as stream:
        info = plistlib.load(stream)
    assert info['NSMicrophoneUsageDescription'].strip()
    assert 'UIBackgroundModes' not in info, 'iOS MVP is foreground-only'
    assert info['CFBundleIdentifier'] == '$(PRODUCT_BUNDLE_IDENTIFIER)'
    assert 'WKApplication' not in info and 'WKWatchOnly' not in info
    phases = [objects[key] for key in target['buildPhases']]
    resources = next(p for p in phases if p['isa'] == 'PBXResourcesBuildPhase')
    resource_paths = {references[objects[key]['fileRef']]['path'] for key in resources['files']}
    assert {'IOS/Assets.xcassets', 'ThirdParty/Pitchy-4.1.0-LICENSE.txt'} <= resource_paths
    asset = ROOT / 'IOS/Assets.xcassets/AppIcon.appiconset'
    for image in json.loads((asset / 'Contents.json').read_text())['images']:
        png = (asset / image['filename']).read_bytes()
        assert png[:8] == b'\x89PNG\r\n\x1a\n'
        assert int.from_bytes(png[16:20], 'big') == int.from_bytes(png[20:24], 'big') == 1024
    scheme = ET.parse(tracked[1])
    for buildable in scheme.findall('.//BuildableReference'):
        identifier = targets[buildable.attrib['BlueprintName']]
        assert buildable.attrib['BlueprintIdentifier'] == identifier
        assert buildable.attrib['BuildableName'] == references[objects[identifier]['productReference']]['path']
        assert buildable.attrib['ReferencedContainer'] == 'container:WatchTunerIOS.xcodeproj'
    build_for_tests = scheme.findall('.//BuildActionEntry[@buildForTesting="YES"]/BuildableReference')
    assert {ref.attrib['BlueprintIdentifier'] for ref in build_for_tests} == {app_id, test_id}
    testable, = scheme.findall('.//TestAction/Testables/TestableReference[@skipped="NO"]/BuildableReference')
    assert testable.attrib['BlueprintIdentifier'] == test_id
    for action in ['LaunchAction', 'ProfileAction']:
        runnable = scheme.find(f'.//{action}/BuildableProductRunnable/BuildableReference')
        assert runnable is not None and runnable.attrib['BlueprintIdentifier'] == app_id
    print(f'PASS: deterministic project, {len(actual)} production sources, UI test target, valid object graph/paths/plist/scheme/icon/license, Watch generator isolation')
    if args.swiftc:
        swift_sources = [str(ROOT / p) for p in actual + sources(tests) if p.startswith(('IOS/', 'IOSUITests/'))]
        subprocess.run([args.swiftc, '-frontend', '-parse', '-swift-version', '6', *swift_sources], check=True)
        print('PASS: iOS Swift syntax parsed (imports and Apple API types are NOT checked)')
        with tempfile.TemporaryDirectory(prefix='watchtuner-input-') as temporary:
            environment = os.environ.copy()
            environment['CLANG_MODULE_CACHE_PATH'] = str(Path(temporary) / 'cache')
            checks = [
                ('IOSToneInputSmoke', ['ToneFrequencyInput'], 'SineOscillator', 'MusicalNote'),
                ('IOSAudioLifetimeSmoke', ['IOSAudioLifetime'], 'AudioLifecycle'),
                ('IOSFavoritesSmoke', ['MetronomeFavorite']),
                ('IOSPracticeControlsSmoke', ['PracticeControls'], 'Metronome', 'MusicalNote'),
                ('IOSPitchHistorySmoke', ['PitchHistory', 'PracticeControls'],
                 'PitchInputLeveling', 'MusicalNote', 'Metronome'),
            ]
            for smoke, adapters, *cores in checks:
                executable = str(Path(temporary) / smoke)
                subprocess.run([args.swiftc, '-O', '-j', '2', '-swift-version', '6',
                                *(str(ROOT / f'IOS/{adapter}.swift') for adapter in adapters),
                                *(str(ROOT / f'Sources/TunerDSP/{core}.swift') for core in cores),
                                str(ROOT / f'Scripts/{smoke}.swift'), '-o', executable],
                               env=environment, check=True)
                subprocess.run([executable], check=True)
    else:
        print('SKIP: Swift syntax parse; swiftc not found')


if __name__ == '__main__':
    main()
