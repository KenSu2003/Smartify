#!/usr/bin/env python3
from pathlib import Path
import hashlib
import json
import plistlib
import os
import re

root = Path(__file__).resolve().parents[1]
existing_project = root / 'Smartify.xcodeproj/project.pbxproj'
existing_team = re.search(r'"?DEVELOPMENT_TEAM"?\s*=\s*"?([A-Z0-9]+)', existing_project.read_text()) if existing_project.exists() else None
signing_team = os.environ.get('SMARTIFY_DEVELOPMENT_TEAM') or (existing_team.group(1) if existing_team else None)
signing_settings = {'DEVELOPMENT_TEAM': signing_team} if signing_team else {}
objects = {}
def oid(key): return hashlib.sha1(key.encode()).hexdigest()[:24].upper()
def add(key, isa, **values):
    identifier = oid(key); objects[identifier] = dict(isa=isa, **values); return identifier
def file(path, kind): return add(path, 'PBXFileReference', lastKnownFileType=kind, path=path, sourceTree='<group>')
def build_file(path, kind):
    ref = file(path, kind)
    return ref, add('build:'+path, 'PBXBuildFile', fileRef=ref)

app_files = [build_file(str(p.relative_to(root)), 'sourcecode.swift') for p in sorted((root/'App').glob('*.swift'))]
ui_files = [build_file(str(p.relative_to(root)), 'sourcecode.swift') for p in sorted((root/'SmartifyUITests').glob('*.swift'))]
resources = [build_file('Resources/Assets.xcassets', 'folder.assetcatalog'), build_file('Resources/Explorer', 'folder')]
product = add('app-product', 'PBXFileReference', explicitFileType='wrapper.application', path='Smartify.app', sourceTree='BUILT_PRODUCTS_DIR')
test_product = add('test-product', 'PBXFileReference', explicitFileType='wrapper.cfbundle', path='SmartifyUITests.xctest', sourceTree='BUILT_PRODUCTS_DIR')
products = add('products', 'PBXGroup', name='Products', sourceTree='<group>', children=[product,test_product])
group = add('group','PBXGroup', sourceTree='<group>', children=[r for r,b in app_files+ui_files+resources]+[products])
package = add('core-package','XCLocalSwiftPackageReference', relativePath='.')
package_product = add('core-product','XCSwiftPackageProductDependency', package=package, productName='SmartifyCore')
package_build = add('core-build','PBXBuildFile', productRef=package_product)

def phase(key, kind, files): return add(key, kind, buildActionMask=2147483647, files=files, runOnlyForDeploymentPostprocessing=0)
app_sources = phase('app-sources','PBXSourcesBuildPhase',[b for r,b in app_files])
app_frameworks = phase('app-frameworks','PBXFrameworksBuildPhase',[package_build])
app_resources = phase('app-resources','PBXResourcesBuildPhase',[b for r,b in resources])
test_sources = phase('test-sources','PBXSourcesBuildPhase',[b for r,b in ui_files])
test_frameworks = phase('test-frameworks','PBXFrameworksBuildPhase',[])

def configurations(key, settings):
    refs = []
    for name in ['Debug','Release']:
        s = dict(settings)
        s.update(SWIFT_OPTIMIZATION_LEVEL='-Onone' if name=='Debug' else '-O', DEBUG_INFORMATION_FORMAT='dwarf' if name=='Debug' else 'dwarf-with-dsym')
        if name=='Debug': s.update(SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG $(inherited)', ENABLE_TESTABILITY='YES', ONLY_ACTIVE_ARCH='YES')
        refs.append(add(key+name,'XCBuildConfiguration', name=name, buildSettings=s))
    return add(key+'configs','XCConfigurationList', buildConfigurations=refs, defaultConfigurationIsVisible=0, defaultConfigurationName='Release')

common = dict(IPHONEOS_DEPLOYMENT_TARGET='17.0', SDKROOT='iphoneos', SWIFT_VERSION='5.0', TARGETED_DEVICE_FAMILY='1', CLANG_ENABLE_MODULES='YES', CLANG_ENABLE_OBJC_ARC='YES')
project_configs = configurations('project',common)
app_configs = configurations('app',dict(PRODUCT_NAME='$(TARGET_NAME)', PRODUCT_BUNDLE_IDENTIFIER='edu.duke.smartify.prototype', INFOPLIST_FILE='Resources/Info.plist', CODE_SIGN_STYLE='Automatic', CURRENT_PROJECT_VERSION='1', MARKETING_VERSION='0.1.0', ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon', LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/Frameworks', SUPPORTED_PLATFORMS='iphoneos iphonesimulator', SUPPORTS_MACCATALYST='NO', **signing_settings))
test_configs = configurations('tests',dict(PRODUCT_NAME='$(TARGET_NAME)', PRODUCT_BUNDLE_IDENTIFIER='edu.duke.smartify.prototype.uitests', GENERATE_INFOPLIST_FILE='YES', TEST_TARGET_NAME='Smartify', CODE_SIGN_STYLE='Automatic', **signing_settings))
app = add('app-target','PBXNativeTarget', name='Smartify', productName='Smartify', productType='com.apple.product-type.application', productReference=product, buildConfigurationList=app_configs, buildPhases=[app_sources,app_frameworks,app_resources], buildRules=[], dependencies=[], packageProductDependencies=[package_product])
proxy = add('test-proxy','PBXContainerItemProxy', containerPortal=oid('project'), proxyType=1, remoteGlobalIDString=app, remoteInfo='Smartify')
dep = add('test-dependency','PBXTargetDependency', target=app, targetProxy=proxy)
test = add('test-target','PBXNativeTarget', name='SmartifyUITests', productName='SmartifyUITests', productType='com.apple.product-type.bundle.ui-testing', productReference=test_product, buildConfigurationList=test_configs, buildPhases=[test_sources,test_frameworks], buildRules=[], dependencies=[dep])
project = add('project','PBXProject', attributes={'BuildIndependentTargetsInParallel':'YES','LastUpgradeCheck':'1600','TargetAttributes':{app:{'CreatedOnToolsVersion':'16.0'},test:{'CreatedOnToolsVersion':'16.0','TestTargetID':app}}}, buildConfigurationList=project_configs, compatibilityVersion='Xcode 14.0', developmentRegion='en', hasScannedForEncodings=0, knownRegions=['en','Base'], mainGroup=group, productRefGroup=products, projectDirPath='', projectRoot='', packageReferences=[package], targets=[app,test])

def encode(value, level=0):
    if isinstance(value, dict):
        return '{\n' + ''.join('\t'*(level+1)+json.dumps(k)+' = '+encode(v,level+1)+';\n' for k,v in value.items()) + '\t'*level+'}'
    if isinstance(value,list): return '(\n'+''.join('\t'*(level+1)+encode(v,level+1)+',\n' for v in value)+'\t'*level+')'
    if isinstance(value,int): return str(value)
    return json.dumps(value)

project_dir=root/'Smartify.xcodeproj'; project_dir.mkdir(exist_ok=True)
(project_dir/'project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(dict(archiveVersion=1,classes={},objectVersion=56,objects=objects,rootObject=project))+'\n')
scheme_dir=project_dir/'xcshareddata/xcschemes'; scheme_dir.mkdir(parents=True,exist_ok=True)
def reference(identifier,name): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{identifier}" BuildableName="{name}" BlueprintName="{name.split(".")[0]}" ReferencedContainer="container:Smartify.xcodeproj"/>'
(scheme_dir/'Smartify.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference(app,'Smartify.app')}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO" parallelizable="NO">{reference(test,'SmartifyUITests.xctest')}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference(app,'Smartify.app')}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference(app,'Smartify.app')}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
info = dict(CFBundleDevelopmentRegion='en',CFBundleDisplayName='Smartify',CFBundleExecutable='$(EXECUTABLE_NAME)',CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)',CFBundleInfoDictionaryVersion='6.0',CFBundleName='$(PRODUCT_NAME)',CFBundlePackageType='APPL',CFBundleShortVersionString='$(MARKETING_VERSION)',CFBundleVersion='$(CURRENT_PROJECT_VERSION)',LSRequiresIPhoneOS=True,NSAlarmKitUsageDescription='Smartify schedules the alarms you create.',NSBluetoothAlwaysUsageDescription='Smartify uses Bluetooth to connect to your bracelet and sensor module, configure alerts, read temperature settings and test vibrations.',UIBackgroundModes=['bluetooth-central'],UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientationPortrait'],UIApplicationSceneManifest={'UIApplicationSupportsMultipleScenes':False},CFBundleLocalizations=['en'])
with (root/'Resources/Info.plist').open('wb') as stream: plistlib.dump(info,stream)
print('Generated Smartify.xcodeproj and shared Smartify scheme.')
