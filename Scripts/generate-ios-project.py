#!/usr/bin/env python3
"""Generate the independent iOS app; never rewrites the Watch project."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / 'WatchTunerIOS.xcodeproj'
# Match the Watch production target. Historical estimators stay in host tests.
HISTORICAL = {'PitchDetector.swift', 'HarmonicSpectrum.swift', 'VocalPeriodEstimator.swift'}
SOURCES = sorted([*ROOT.glob('IOS/*.swift'),
                  *(p for p in ROOT.glob('Sources/TunerDSP/*.swift') if p.name not in HISTORICAL)])
uid = lambda n: f'{n:024X}'
entries = []

def obj(number, body):
    entries.append(f'{uid(number)} = {{{body}}};')

for i, path in enumerate(SOURCES):
    obj(100+i, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path.relative_to(ROOT)}"; sourceTree = SOURCE_ROOT;')
    obj(200+i, f'isa = PBXBuildFile; fileRef = {uid(100+i)};')
obj(1, f'isa = PBXProject; attributes = {{LastSwiftUpdateCheck = 1600; LastUpgradeCheck = 1600; }}; buildConfigurationList = {uid(8)}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base); mainGroup = {uid(2)}; productRefGroup = {uid(3)}; projectDirPath = ""; projectRoot = ""; targets = ({uid(4)}, {uid(30)});')
obj(2, f'isa = PBXGroup; children = ({", ".join(uid(100+i) for i in range(len(SOURCES)))}, {uid(14)}, {uid(17)}, {uid(31)}, {uid(3)}); sourceTree = "<group>";')
obj(3, f'isa = PBXGroup; children = ({uid(5)}, {uid(32)}); name = Products; sourceTree = "<group>";')
obj(4, f'isa = PBXNativeTarget; buildConfigurationList = {uid(9)}; buildPhases = ({uid(6)}, {uid(7)}, {uid(16)}); buildRules = (); dependencies = (); name = WatchTunerIOS; productName = WatchTunerIOS; productReference = {uid(5)}; productType = "com.apple.product-type.application";')
obj(5, 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "Watch Tuner.app"; sourceTree = BUILT_PRODUCTS_DIR;')
obj(6, f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({", ".join(uid(200+i) for i in range(len(SOURCES)))}); runOnlyForDeploymentPostprocessing = 0;')
obj(7, 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj(14, 'isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = IOS/Assets.xcassets; sourceTree = SOURCE_ROOT;')
obj(15, f'isa = PBXBuildFile; fileRef = {uid(14)};')
obj(16, f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({uid(15)}, {uid(18)}); runOnlyForDeploymentPostprocessing = 0;')
obj(17, 'isa = PBXFileReference; lastKnownFileType = text; path = ThirdParty/Pitchy-4.1.0-LICENSE.txt; sourceTree = SOURCE_ROOT;')
obj(18, f'isa = PBXBuildFile; fileRef = {uid(17)};')
obj(8, f'isa = XCConfigurationList; buildConfigurations = ({uid(10)}, {uid(11)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj(9, f'isa = XCConfigurationList; buildConfigurations = ({uid(12)}, {uid(13)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
for number, name in [(10, 'Debug'), (11, 'Release')]:
    debug = 'SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG; ' if name == 'Debug' else ''
    optimization = '-Onone' if name == 'Debug' else '-O'
    obj(number, f'isa = XCBuildConfiguration; buildSettings = {{CLANG_ENABLE_MODULES = YES; SWIFT_VERSION = 6.0; SWIFT_OPTIMIZATION_LEVEL = "{optimization}"; SDKROOT = iphoneos; {debug}}}; name = {name};')
settings = '''ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon; CODE_SIGN_STYLE = Automatic; CURRENT_PROJECT_VERSION = 1; GENERATE_INFOPLIST_FILE = NO; INFOPLIST_FILE = IOS/Info.plist; IPHONEOS_DEPLOYMENT_TARGET = 18.0; MARKETING_VERSION = 0.1; PRODUCT_BUNDLE_IDENTIFIER = local.watchtuner.ios; PRODUCT_NAME = "Watch Tuner"; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"; SUPPORTS_MACCATALYST = NO; SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO; TARGETED_DEVICE_FAMILY = "1,2"; SWIFT_STRICT_CONCURRENCY = complete; SWIFT_ACTIVE_COMPILATION_CONDITIONS = "$(inherited) WATCHTUNER_APP"; ENABLE_USER_SCRIPT_SANDBOXING = YES; LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";'''
for number, name in [(12, 'Debug'), (13, 'Release')]:
    obj(number, f'isa = XCBuildConfiguration; buildSettings = {{{settings}}}; name = {name};')

# The UI runner links only its own tests and launches the app through XCTest.
obj(30, f'isa = PBXNativeTarget; buildConfigurationList = {uid(36)}; buildPhases = ({uid(34)}, {uid(35)}); buildRules = (); dependencies = ({uid(40)}); name = WatchTunerIOSUITests; productName = WatchTunerIOSUITests; productReference = {uid(32)}; productType = "com.apple.product-type.bundle.ui-testing";')
obj(31, 'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "IOSUITests/WatchTunerIOSUITests.swift"; sourceTree = SOURCE_ROOT;')
obj(32, 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = WatchTunerIOSUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
obj(33, f'isa = PBXBuildFile; fileRef = {uid(31)};')
obj(34, f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({uid(33)}); runOnlyForDeploymentPostprocessing = 0;')
obj(35, 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj(36, f'isa = XCConfigurationList; buildConfigurations = ({uid(37)}, {uid(38)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
for number, name in [(37, 'Debug'), (38, 'Release')]:
    obj(number, f'isa = XCBuildConfiguration; buildSettings = {{CODE_SIGN_STYLE = Automatic; GENERATE_INFOPLIST_FILE = YES; PRODUCT_BUNDLE_IDENTIFIER = local.watchtuner.ios.uitests; PRODUCT_NAME = "$(TARGET_NAME)"; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"; TARGETED_DEVICE_FAMILY = "1,2"; IPHONEOS_DEPLOYMENT_TARGET = 18.0; TEST_TARGET_NAME = WatchTunerIOS; }}; name = {name};')
obj(39, f'isa = PBXContainerItemProxy; containerPortal = {uid(1)}; proxyType = 1; remoteGlobalIDString = {uid(4)}; remoteInfo = WatchTunerIOS;')
obj(40, f'isa = PBXTargetDependency; target = {uid(4)}; targetProxy = {uid(39)};')

PROJECT.mkdir(exist_ok=True)
(PROJECT / 'project.pbxproj').write_text('// !$*UTF8*$!\n{archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n' + '\n'.join(entries) + f'\n}}; rootObject = {uid(1)}; }}\n')
reference = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid(4)}" BuildableName="Watch Tuner.app" BlueprintName="WatchTunerIOS" ReferencedContainer="container:WatchTunerIOS.xcodeproj"/>'
test_reference = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid(30)}" BuildableName="WatchTunerIOSUITests.xctest" BlueprintName="WatchTunerIOSUITests" ReferencedContainer="container:WatchTunerIOS.xcodeproj"/>'
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference}</BuildActionEntry>
    <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{test_reference}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables><TestableReference skipped="NO" parallelizable="NO">{test_reference}</TestableReference></Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
scheme_path = PROJECT / 'xcshareddata/xcschemes'
scheme_path.mkdir(parents=True, exist_ok=True)
(scheme_path / 'WatchTunerIOS.xcscheme').write_text(scheme)
print(f'Generated {PROJECT.name} with {len(SOURCES)} Swift source files')
