#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""忆芊播放器 · Apple 平台工程生成与打包脚本（iOS / macOS）

在本机生成完整 Xcode 工程与可分发工程压缩包；
若在 macOS 上执行且已安装 Xcode，会自动调用 xcodebuild 生成 .ipa / .app 产物。
"""
import hashlib
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
APP = ROOT / "YiQianPlayer"
SHARED = APP / "Shared"
OUT = ROOT / "输出"
DEMO_SRC = Path("D:/音乐/安卓/YiQianPlayer/app/src/main/assets/demo/qianqianquege.flac")

SWIFT_FILES = [
    "AudioFormat.swift", "Lyrics.swift", "Equalizer.swift", "Spectrum.swift",
    "Track.swift", "AudioEngine.swift", "PlayerStore.swift", "ContentView.swift"
]


def uid(key: str) -> str:
    return hashlib.md5(key.encode("utf-8")).hexdigest().upper()[:24]


def pbxproj(platform: str, swift_files: list[str]) -> str:
    is_ios = platform == "iOS"
    app_file = "YiQianPlayerApp.swift"
    all_files = [app_file] + swift_files
    build_id = uid(platform + ":build")
    target_id = uid(platform + ":target")
    prod_id = uid(platform + ":product")
    group_main = uid(platform + ":main")
    group_app = uid(platform + ":app")
    group_shared = uid(platform + ":shared")
    group_prod = uid(platform + ":products")

    file_refs = []
    build_files = []
    for f in all_files:
        is_shared = f in swift_files
        ref = uid(platform + ":ref:" + f)
        bld = uid(platform + ":bld:" + f)
        path = "../Shared/" + f if is_shared else f
        file_refs.append(
            f'\t\t{ref} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path}"; sourceTree = "<group>"; }};'
        )
        build_files.append(
            f'\t\t{bld} /* {f} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {f} */; }};'
        )
    res_ref = uid(platform + ":res:flac")
    res_bld = uid(platform + ":resbld:flac")
    file_refs.append(
        f'\t\t{res_ref} /* qianqianquege.flac */ = {{isa = PBXFileReference; lastKnownFileType = file; path = qianqianquege.flac; sourceTree = "<group>"; }};'
    )
    build_files.append(
        f'\t\t{res_bld} /* qianqianquege.flac in Resources */ = {{isa = PBXBuildFile; fileRef = {res_ref} /* qianqianquege.flac */; }};'
    )
    asset_ref = uid(platform + ":res:assets")
    asset_bld = uid(platform + ":resbld:assets")
    file_refs.append(
        f'\t\t{asset_ref} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; }};'
    )
    build_files.append(
        f'\t\t{asset_bld} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {asset_ref} /* Assets.xcassets */; }};'
    )
    app_ref = uid(platform + ":app_ref")
    file_refs.append(
        f'\t\t{app_ref} /* YiQianPlayer.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = YiQianPlayer.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    plist_ref = uid(platform + ":plist")
    file_refs.append(
        f'\t\t{plist_ref} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};'
    )

    app_children = "\n".join(
        [f'\t\t\t\t{uid(platform + ":ref:" + f)} /* {f} */,'
         for f in all_files if f not in swift_files]
        + [f'\t\t\t\t{plist_ref} /* Info.plist */,',
           f'\t\t\t\t{asset_ref} /* Assets.xcassets */,',
           f'\t\t\t\t{res_ref} /* qianqianquege.flac */,']
    )
    shared_children = "\n".join(
        f'\t\t\t\t{uid(platform + ":ref:" + f)} /* {f} */,' for f in swift_files
    )
    sources_phase = uid(platform + ":sources")
    resources_phase = uid(platform + ":resources")
    frameworks_phase = uid(platform + ":frameworks")
    build_files_section = "\n".join(build_files)
    sources_build = "\n".join(
        f'\t\t\t\t{uid(platform + ":bld:" + f)} /* {f} in Sources */,' for f in all_files
    )

    if is_ios:
        platform_settings = """\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 15.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t\tUI_FILESHARING_ENABLED = YES;
\t\t\t\tSUPPORTS_DOCUMENTS_IN_PLACE = YES;
\t\t\t\tASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"""
        bundle_id = "com.yiqian.player"
    else:
        platform_settings = """\t\t\t\tSDKROOT = macosx;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 12.0;
\t\t\t\tLS_MINIMUM_SYSTEM_VERSION = 12.0;
\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"""
        bundle_id = "com.yiqian.player.mac"

    return f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{build_files_section}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{group_main} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{group_app} /* {platform} */,
\t\t\t\t{group_shared} /* Shared */,
\t\t\t\t{group_prod} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{group_app} /* {platform} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{app_children}
\t\t\t);
\t\t\tpath = {platform};
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{group_shared} /* Shared */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{shared_children}
\t\t\t);
\t\t\tpath = ../Shared;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{group_prod} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{app_ref} /* YiQianPlayer.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{target_id} /* YiQianPlayer */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {build_id} /* Build configuration list for PBXNativeTarget "YiQianPlayer" */;
\t\t\tbuildPhases = (
\t\t\t\t{sources_phase} /* Sources */,
\t\t\t\t{frameworks_phase} /* Frameworks */,
\t\t\t\t{resources_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = YiQianPlayer;
\t\t\tproductName = YiQianPlayer;
\t\t\tproductReference = {app_ref} /* YiQianPlayer.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{uid(platform + ":project")} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1500;
\t\t\t\tLastUpgradeCheck = 1500;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {uid(platform + ":proj_cfg")} /* Build configuration list for PBXProject "YiQianPlayer" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t\t"zh-Hans",
\t\t\t);
\t\t\tmainGroup = {group_main};
\t\t\tproductRefGroup = {group_prod} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{target_id} /* YiQianPlayer */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t{asset_bld} /* Assets.xcassets in Resources */,
\t\t\t\t{res_bld} /* qianqianquege.flac in Resources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{sources_build}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
\t\t{uid(platform + ":proj:debug")} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu11;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 15.0;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 12.0;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = {('iphoneos' if is_ios else 'macosx')};
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{uid(platform + ":proj:release")} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu11;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 15.0;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 12.0;
\t\t\t\tSDKROOT = {('iphoneos' if is_ios else 'macosx')};
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{uid(platform + ":tgt:debug")} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {platform}/Info.plist;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {bundle_id};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
{platform_settings}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{uid(platform + ":tgt:release")} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {platform}/Info.plist;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {bundle_id};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
{platform_settings}
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{uid(platform + ":proj_cfg")} /* Build configuration list for PBXProject "YiQianPlayer" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{uid(platform + ":proj:debug")} /* Debug */,
\t\t\t\t{uid(platform + ":proj:release")} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{build_id} /* Build configuration list for PBXNativeTarget "YiQianPlayer" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{uid(platform + ":tgt:debug")} /* Debug */,
\t\t\t\t{uid(platform + ":tgt:release")} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {uid(platform + ":project")} /* Project object */;
}}
"""


def info_plist(platform: str) -> str:
    if platform == "iOS":
        extra = """\t<key>UIFileSharingEnabled</key>
\t<true/>
\t<key>LSSupportsOpeningDocumentsInPlace</key>
\t<true/>
\t<key>UILaunchScreen</key>
\t<dict/>
\t<key>UIBackgroundModes</key>
\t<array>
\t\t<string>audio</string>
\t</array>
\t<key>UIDeviceFamily</key>
\t<array>
\t\t<integer>1</integer>
\t\t<integer>2</integer>
\t</array>"""
    else:
        extra = """\t<key>LSMinimumSystemVersion</key>
\t<string>12.0</string>
\t<key>NSHighResolutionCapable</key>
\t<true/>"""
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>CFBundleDevelopmentRegion</key>
\t<string>zh_CN</string>
\t<key>CFBundleDisplayName</key>
\t<string>忆芊播放器</string>
\t<key>CFBundleExecutable</key>
\t<string>$(EXECUTABLE_NAME)</string>
\t<key>CFBundleIdentifier</key>
\t<string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
\t<key>CFBundleInfoDictionaryVersion</key>
\t<string>6.0</string>
\t<key>CFBundleName</key>
\t<string>$(PRODUCT_NAME)</string>
\t<key>CFBundlePackageType</key>
\t<string>APPL</string>
\t<key>CFBundleShortVersionString</key>
\t<string>1.0.0</string>
\t<key>CFBundleVersion</key>
\t<string>1</string>
{extra}
</dict>
</plist>
"""


APP_SWIFT = """import SwiftUI

@main
struct YiQianPlayerApp: App {
    @StateObject private var store = PlayerStore()
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(store)
        }
    }
}
"""


def scheme_xml(platform: str) -> str:
    target_id = uid(platform + ":target")
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1500" version="1.3">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
            <BuildableReference
               BuildableIdentifier="primary"
               BlueprintIdentifier="{target_id}"
               BuildableName="YiQianPlayer.app"
               BlueprintName="YiQianPlayer"
               ReferencedContainer="container:YiQianPlayer.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
      <Testables>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference
            BuildableIdentifier="primary"
            BlueprintIdentifier="{target_id}"
            BuildableName="YiQianPlayer.app"
            BlueprintName="YiQianPlayer"
            ReferencedContainer="container:YiQianPlayer.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference
            BuildableIdentifier="primary"
            BlueprintIdentifier="{target_id}"
            BuildableName="YiQianPlayer.app"
            BlueprintName="YiQianPlayer"
            ReferencedContainer="container:YiQianPlayer.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration="Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES">
   </ArchiveAction>
</Scheme>
"""


BUILD_IPA_SH = """#!/usr/bin/env bash
# 忆芊播放器 · iOS IPA 一键打包脚本（必须在 macOS + Xcode 环境运行）
# 用法：
#   ./build_ipa.sh development                 # 开发签名（Xcode 登录 Apple ID，装到已注册设备）
#   ./build_ipa.sh ad-hoc                      # Ad Hoc 分发
#   ./build_ipa.sh app-store                   # App Store 分发
#   DEVELOPMENT_TEAM=XXXXXXXXXX ./build_ipa.sh development
set -euo pipefail
cd "$(dirname "$0")"

METHOD="${1:-development}"
TEAM="${DEVELOPMENT_TEAM:-}"
PROJ="YiQianPlayer/iOS/YiQianPlayer.xcodeproj"
OUT="YiQianPlayer/iOS/输出"
ARCHIVE="$OUT/YiQianPlayer.xcarchive"

case "$METHOD" in
  development|ad-hoc|app-store) ;;
  *) echo "未知导出方式: $METHOD（可选 development / ad-hoc / app-store）" >&2; exit 1 ;;
esac

xcodebuild -version
mkdir -p "$OUT"

ARCHIVE_ARGS=(-project "$PROJ" -scheme YiQianPlayer -configuration Release
              -sdk generic/platform=iOS -archivePath "$ARCHIVE")
if [ -n "$TEAM" ]; then
  ARCHIVE_ARGS+=(CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$TEAM")
fi
xcodebuild "${ARCHIVE_ARGS[@]}" archive

TEAM_ENTRY=""
if [ -n "$TEAM" ]; then
  TEAM_ENTRY="  <key>teamID</key><string>$TEAM</string>"
fi
cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>$METHOD</string>
  <key>signingStyle</key><string>automatic</string>
$TEAM_ENTRY
</dict></plist>
EOF

EXPORT_ARGS=(-exportArchive -archivePath "$ARCHIVE"
             -exportOptionsPlist "$OUT/ExportOptions.plist" -exportPath "$OUT")
xcodebuild "${EXPORT_ARGS[@]}"

IPA="$OUT/YiQianPlayer.ipa"
if [ -f "$IPA" ]; then
  echo "DONE: $IPA"
else
  echo "导出完成但未找到 $IPA，请检查 $OUT" >&2
  exit 1
fi
"""


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for platform in ("iOS", "macOS"):
        pdir = APP / platform
        (pdir / "YiQianPlayer.xcodeproj").mkdir(parents=True, exist_ok=True)
        (pdir / "YiQianPlayerApp.swift").write_text(APP_SWIFT, encoding="utf-8")
        (pdir / "Info.plist").write_text(info_plist(platform), encoding="utf-8")
        if platform == "iOS":
            (pdir / "ExportOptions.plist").write_text(
                '<?xml version="1.0" encoding="UTF-8"?>\n'
                '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
                '<plist version="1.0"><dict>\n'
                '\t<key>method</key><string>development</string>\n'
                '\t<key>signingStyle</key><string>automatic</string>\n'
                '</dict></plist>\n', encoding="utf-8")
        (pdir / "YiQianPlayer.xcodeproj" / "project.pbxproj").write_text(
            pbxproj(platform, SWIFT_FILES), encoding="utf-8"
        )
        scheme_dir = pdir / "YiQianPlayer.xcodeproj" / "xcshareddata" / "xcschemes"
        scheme_dir.mkdir(parents=True, exist_ok=True)
        (scheme_dir / "YiQianPlayer.xcscheme").write_text(
            scheme_xml(platform), encoding="utf-8", newline="\n"
        )
        if platform == "iOS":
            # 保持 LF 换行，避免 Windows 写出的 CRLF 导致 macOS bash 报错
            (pdir / "build_ipa.sh").write_bytes(BUILD_IPA_SH.encode("utf-8"))
        if DEMO_SRC.is_file():
            shutil.copy2(DEMO_SRC, pdir / "qianqianquege.flac")
        zip_path = OUT / f"YiQianPlayer_{platform}_Xcode工程.zip"
        with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
            for path in [APP / "Shared", pdir]:
                for f in sorted(path.rglob("*")):
                    if f.is_file() and "__pycache__" not in str(f):
                        arcname = f.relative_to(APP).as_posix()
                        if arcname.endswith(".sh"):
                            info = zipfile.ZipInfo(arcname)
                            info.compress_type = zipfile.ZIP_DEFLATED
                            info.external_attr = 0o755 << 16
                            z.writestr(info, f.read_bytes())
                        else:
                            z.write(f, arcname)
        print(f"PACKED: {zip_path} ({zip_path.stat().st_size} bytes)")

    # macOS 本机可直接 xcodebuild 出 .app / .ipa
    if sys.platform == "darwin":
        for platform, sdk, dest in (("iOS", "generic/platform=iOS", "YiQianPlayer_iOS.ipa"),
                                    ("macOS", "macosx", "YiQianPlayer_macOS.app")):
            pdir = APP / platform
            cmd = ["xcodebuild", "-project", str(pdir / "YiQianPlayer.xcodeproj"),
                   "-scheme", "YiQianPlayer", "-configuration", "Release", "-sdk", sdk]
            if platform == "iOS":
                cmd += ["-archivePath", str(OUT / "YiQianPlayer.xcarchive"), "archive"]
                subprocess.run(cmd, check=False)
                exp = ["xcodebuild", "-exportArchive", "-archivePath",
                       str(OUT / "YiQianPlayer.xcarchive"), "-exportOptionsPlist",
                       str(pdir / "ExportOptions.plist"), "-exportPath", str(OUT)]
                subprocess.run(exp, check=False)
            else:
                cmd += ["-derivedDataPath", str(OUT / "macos_build"), "build"]
                subprocess.run(cmd, check=False)
                built = OUT / "macos_build" / "Build" / "Products" / "Release" / "YiQianPlayer.app"
                if built.exists():
                    shutil.copytree(built, OUT / dest, dirs_exist_ok=True)
                    print(f"BUILD: {OUT / dest}")


if __name__ == "__main__":
    main()
