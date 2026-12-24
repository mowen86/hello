#!/usr/bin/env bash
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
