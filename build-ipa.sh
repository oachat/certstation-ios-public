#!/bin/bash
# 在 macOS 上构建前台、后台两个未签名 IPA，产物在 build/ 下。
# 依赖：Xcode 15+、xcodegen（brew install xcodegen）。
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "缺少 xcodegen，请先执行: brew install xcodegen" >&2
  exit 1
fi

xcodegen

build_ipa() {
  local scheme="$1" out="$2"
  echo "==> 构建 $scheme"
  xcodebuild -project CertStation.xcodeproj -scheme "$scheme" \
    -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
    -derivedDataPath "build/$scheme" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    clean build

  local app="build/$scheme/Build/Products/Release-iphoneos/$scheme.app"
  if [ ! -d "$app" ]; then
    echo "未找到构建产物: $app" >&2
    exit 1
  fi
  rm -rf "build/Payload-$scheme"
  mkdir -p "build/Payload-$scheme/Payload"
  cp -R "$app" "build/Payload-$scheme/Payload/"
  (cd "build/Payload-$scheme" && zip -qry "../$out.ipa" Payload)
  echo "==> 已生成 build/$out.ipa"
}

build_ipa CertUser CertStation-User
build_ipa CertAdmin CertStation-Admin
