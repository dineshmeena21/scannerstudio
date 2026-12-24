#!/usr/bin/env python3
"""Generate the checked-in Xcode project with only Python's standard library."""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1] / 'ios-app'
objects = {}

def identifier(name):
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()

def add(object_name, isa, **values):
    key = identifier(object_name)
    objects[key] = {'isa': isa, **values}
    return key

def serialize(value, level=0):
    if isinstance(value, dict):
        lines = ['{']
        for key, item in value.items():
            lines.append('\t' * (level + 1) + json.dumps(key) + ' = ' + serialize(item, level + 1) + ';')
        return '\n'.join(lines) + '\n' + '\t' * level + '}'
    if isinstance(value, list):
        return '(\n' + ''.join('\t' * (level + 1) + serialize(item, level + 1) + ',\n' for item in value) + '\t' * level + ')'
    if isinstance(value, int):
        return str(value)
    return json.dumps(value)

sources, resources, refs = [], [], []
for path in sorted((ROOT / 'ScannerStudio').rglob('*')):
    if path.suffix not in {'.swift', '.plist', '.xcprivacy', '.xcassets'}:
        continue
    relative = str(path.relative_to(ROOT))
    kind = {'.swift': 'sourcecode.swift', '.plist': 'text.plist.xml', '.xcprivacy': 'text.xml', '.xcassets': 'folder.assetcatalog'}[path.suffix]
    ref = add('file:' + relative, 'PBXFileReference', lastKnownFileType=kind, path=relative, sourceTree='<group>')
    refs.append(ref)
    if path.suffix != '.plist':
        build = add('build:' + relative, 'PBXBuildFile', fileRef=ref)
        (sources if path.suffix == '.swift' else resources).append(build)

app_ref = add('product', 'PBXFileReference', explicitFileType='wrapper.application', includeInIndex=0,
              path='ScannerStudio.app', sourceTree='BUILT_PRODUCTS_DIR')
products = add('products', 'PBXGroup', children=[app_ref], name='Products', sourceTree='<group>')
main = add('main', 'PBXGroup', children=refs + [products], sourceTree='<group>')
source_phase = add('sources', 'PBXSourcesBuildPhase', buildActionMask=2147483647, files=sources, runOnlyForDeploymentPostprocessing=0)
resource_phase = add('resources', 'PBXResourcesBuildPhase', buildActionMask=2147483647, files=resources, runOnlyForDeploymentPostprocessing=0)
framework_phase = add('frameworks', 'PBXFrameworksBuildPhase', buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)

project_configs, app_configs = [], []
for name in ('Debug', 'Release'):
    project_settings = {
        'ALWAYS_SEARCH_USER_PATHS': 'NO', 'CLANG_ENABLE_MODULES': 'YES', 'CLANG_ENABLE_OBJC_ARC': 'YES',
        'CLANG_WARN_DOCUMENTATION_COMMENTS': 'YES', 'GCC_C_LANGUAGE_STANDARD': 'gnu17',
        'IPHONEOS_DEPLOYMENT_TARGET': '17.0', 'SDKROOT': 'iphoneos', 'SWIFT_VERSION': '5.0',
        'ENABLE_STRICT_OBJC_MSGSEND': 'YES', 'SWIFT_OPTIMIZATION_LEVEL': '-Onone' if name == 'Debug' else '-O',
        'DEBUG_INFORMATION_FORMAT': 'dwarf' if name == 'Debug' else 'dwarf-with-dsym',
        'ENABLE_TESTABILITY': 'YES' if name == 'Debug' else 'NO',
        'SWIFT_ACTIVE_COMPILATION_CONDITIONS': 'DEBUG $(inherited)' if name == 'Debug' else '$(inherited)',
    }
    target_settings = {
        'ASSETCATALOG_COMPILER_APPICON_NAME': 'AppIcon', 'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME': 'AccentColor',
        'CODE_SIGN_STYLE': 'Automatic', 'CURRENT_PROJECT_VERSION': '1', 'DEVELOPMENT_TEAM': '',
        'GENERATE_INFOPLIST_FILE': 'NO', 'INFOPLIST_FILE': 'ScannerStudio/Resources/Info.plist',
        'LD_RUNPATH_SEARCH_PATHS': ['$(inherited)', '@executable_path/Frameworks'],
        'MARKETING_VERSION': '0.9.0', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.kanwat.scannerstudio.iphone',
        'PRODUCT_NAME': '$(TARGET_NAME)', 'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator',
        'SUPPORTS_MACCATALYST': 'NO', 'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD': 'NO',
        'SWIFT_EMIT_LOC_STRINGS': 'YES', 'TARGETED_DEVICE_FAMILY': '1',
    }
    project_configs.append(add('project:' + name, 'XCBuildConfiguration', buildSettings=project_settings, name=name))
    app_configs.append(add('app:' + name, 'XCBuildConfiguration', buildSettings=target_settings, name=name))

project_list = add('project-configs', 'XCConfigurationList', buildConfigurations=project_configs, defaultConfigurationIsVisible=0, defaultConfigurationName='Release')
app_list = add('app-configs', 'XCConfigurationList', buildConfigurations=app_configs, defaultConfigurationIsVisible=0, defaultConfigurationName='Release')
target = add('target', 'PBXNativeTarget', buildConfigurationList=app_list, buildPhases=[source_phase, framework_phase, resource_phase],
             buildRules=[], dependencies=[], name='ScannerStudio', productName='ScannerStudio', productReference=app_ref,
             productType='com.apple.product-type.application')
project = add('project', 'PBXProject', attributes={'BuildIndependentTargetsInParallel': 'YES', 'LastUpgradeCheck': '1600',
              'TargetAttributes': {target: {'CreatedOnToolsVersion': '16.0', 'ProvisioningStyle': 'Automatic'}}},
              buildConfigurationList=project_list, compatibilityVersion='Xcode 14.0', developmentRegion='en', hasScannedForEncodings=0,
              knownRegions=['en', 'Base'], mainGroup=main, productRefGroup=products, projectDirPath='', projectRoot='', targets=[target])
bundle = ROOT / 'ScannerStudio.xcodeproj'
bundle.mkdir(exist_ok=True)
(bundle / 'project.pbxproj').write_text('// !$*UTF8*$!\n' + serialize({'archiveVersion': 1, 'classes': {}, 'objectVersion': 56, 'objects': objects, 'rootObject': project}) + '\n')
schemes = bundle / 'xcshareddata/xcschemes'
schemes.mkdir(parents=True, exist_ok=True)
reference = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="ScannerStudio.app" BlueprintName="ScannerStudio" ReferencedContainer="container:ScannerStudio.xcodeproj"/>'
(schemes / 'ScannerStudio.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables/></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
workspace = bundle / 'project.xcworkspace'
workspace.mkdir(exist_ok=True)
(workspace / 'contents.xcworkspacedata').write_text('<?xml version="1.0" encoding="UTF-8"?><Workspace version="1.0"><FileRef location="self:"/></Workspace>\n')
print(f'Generated {bundle}')
