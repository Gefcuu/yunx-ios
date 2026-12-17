#!/usr/bin/env bash
set -euo pipefail

# Generate and configure the iOS Runner project for YunX (云析).
# Intended to run on macOS (GitHub Actions or local Mac) from the repo root.

if [ -f "$PWD/pubspec.yaml" ]; then
  ROOT_DIR="$PWD"
else
  ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi
cd "$ROOT_DIR"

echo "==> [1/6] Generating base iOS project with flutter create..."
flutter create --platforms=ios --org com.yunx --project-name yunx .

echo "==> [2/6] Installing YunxIosBridge local pod & Podfile..."
rm -rf ios/YunxIosBridge
cp -R ios_port/YunxIosBridge ios/YunxIosBridge
cp ios_port/Podfile ios/Podfile

if [ -d "${GOPEED_XCFRAMEWORK_PATH:-}" ]; then
  echo "Copying Libgopeed.xcframework from ${GOPEED_XCFRAMEWORK_PATH}..."
  rm -rf ios/YunxIosBridge/Libgopeed.xcframework
  cp -R "${GOPEED_XCFRAMEWORK_PATH}" ios/YunxIosBridge/Libgopeed.xcframework
fi

if [ ! -d "ios/YunxIosBridge/Libgopeed.xcframework" ]; then
  echo "::error::Missing ios/YunxIosBridge/Libgopeed.xcframework"
  exit 1
fi

echo "==> [3/6] Patching ios/Runner.xcodeproj deployment target & bundle id..."
python3 - <<'PY'
from pathlib import Path
import re

pbx = Path("ios/Runner.xcodeproj/project.pbxproj")
text = pbx.read_text(encoding="utf-8")
text = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;", "IPHONEOS_DEPLOYMENT_TARGET = 15.0;", text)
text = text.replace("PRODUCT_BUNDLE_IDENTIFIER = com.yunx.yunx;", "PRODUCT_BUNDLE_IDENTIFIER = com.yunx.flutter;")
pbx.write_text(text, encoding="utf-8")
print("Updated project.pbxproj")
PY

echo "==> [4/6] Patching ios/Runner/AppDelegate.swift to register YunxIosBridgePlugin..."
python3 - <<'PY'
from pathlib import Path
import re

path = Path("ios/Runner/AppDelegate.swift")
text = path.read_text(encoding="utf-8")

if "import YunxIosBridge" not in text:
    text = text.replace("import Flutter\n", "import Flutter\nimport YunxIosBridge\n", 1)

if "YunxIosBridgePlugin.register" not in text:
    match = re.search(r"([ \t]*)GeneratedPluginRegistrant\.register\(with:\s*([^)]+)\)", text)
    if not match:
        raise SystemExit("Could not find GeneratedPluginRegistrant.register(with: ...) in AppDelegate.swift")
    indent, registry_expr = match.group(1), match.group(2).strip()
    injection = (
        f"{match.group(0)}\n"
        f"{indent}if let yunxRegistrar = ({registry_expr}).registrar(forPlugin: \"YunxIosBridgePlugin\") {{\n"
        f"{indent}  YunxIosBridgePlugin.register(with: yunxRegistrar)\n"
        f"{indent}}}"
    )
    text = text[:match.start()] + injection + text[match.end():]

path.write_text(text, encoding="utf-8")
print("--- AppDelegate.swift ---")
print(text)
PY

echo "==> [5/6] Configuring ios/Runner/Info.plist..."
PLIST="ios/Runner/Info.plist"
pb() {
  /usr/libexec/PlistBuddy -c "$1" "$PLIST"
}
set_plist() {
  local key="$1"
  local type="$2"
  local val="$3"
  pb "Delete :$key" 2>/dev/null || true
  pb "Add :$key $type $val"
}

set_plist "CFBundleDisplayName" "string" "云析"
set_plist "UIFileSharingEnabled" "bool" "true"
set_plist "LSSupportsOpeningDocumentsInPlace" "bool" "true"
set_plist "CADisableMinimumFrameDurationOnPhone" "bool" "true"
set_plist "UIApplicationSupportsIndirectInputEvents" "bool" "true"
set_plist "NSPhotoLibraryAddUsageDescription" "string" "云析需要相册写入权限以保存图片到系统相册"
set_plist "NSPhotoLibraryUsageDescription" "string" "云析需要访问相册以选择要上传的图片或视频"
set_plist "NSLocalNetworkUsageDescription" "string" "云析使用本地回环服务运行内置下载内核"

# Allow localhost Gopeed REST API and HTTP netdisk direct links
pb "Delete :NSAppTransportSecurity" 2>/dev/null || true
pb "Add :NSAppTransportSecurity dict"
pb "Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true"
pb "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true"

# Register yunx:// deep link scheme
pb "Delete :CFBundleURLTypes" 2>/dev/null || true
pb "Add :CFBundleURLTypes array"
pb "Add :CFBundleURLTypes:0 dict"
pb "Add :CFBundleURLTypes:0:CFBundleTypeRole string Editor"
pb "Add :CFBundleURLTypes:0:CFBundleURLName string com.yunx.flutter"
pb "Add :CFBundleURLTypes:0:CFBundleURLSchemes array"
pb "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string yunx"

# Query schemes for opening external links / QQ group
pb "Delete :LSApplicationQueriesSchemes" 2>/dev/null || true
pb "Add :LSApplicationQueriesSchemes array"
pb "Add :LSApplicationQueriesSchemes:0 string http"
pb "Add :LSApplicationQueriesSchemes:1 string https"
pb "Add :LSApplicationQueriesSchemes:2 string mqqopensdkapi"
pb "Add :LSApplicationQueriesSchemes:3 string mqqapi"

echo "==> [6/6] Generating iOS AppIcon assets from assets/icon/app_icon.png..."
SRC_ICON="assets/icon/app_icon.png"
ICONSET="ios/Runner/Assets.xcassets/AppIcon.appiconset"
if [ -f "$SRC_ICON" ] && [ -d "$ICONSET" ]; then
  for png in "$ICONSET"/*.png; do
    [ -f "$png" ] || continue
    dims="$(sips -g pixelWidth -g pixelHeight "$png" | awk '/pixelWidth|pixelHeight/{print $2}')"
    w="$(echo "$dims" | sed -n '1p')"
    h="$(echo "$dims" | sed -n '2p')"
    if [ -n "$w" ] && [ -n "$h" ]; then
      sips -z "$h" "$w" "$SRC_ICON" --out "$png" >/dev/null
    fi
  done
  echo "Updated AppIcon images in $ICONSET"
fi

echo "==> iOS project setup complete!"
