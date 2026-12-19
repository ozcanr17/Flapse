#!/usr/bin/env bash

set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

pass() {
  echo "PASS: $*"
}

case "${1:-}" in
  ""|--require-live-policy) ;;
  *) fail "Kullanım: $0 [--require-live-policy]" ;;
esac

for plist in \
  Flapse/Info.plist \
  Flapse/Flapse.entitlements \
  Flapse/PrivacyInfo.xcprivacy \
  Widgets/Info.plist \
  Widgets/FlapseWidgets.entitlements \
  Widgets/PrivacyInfo.xcprivacy; do
  plutil -lint "$plist" >/dev/null || fail "Geçersiz plist: $plist"
done
pass "Info.plist, entitlement ve privacy manifest dosyaları geçerli"

for catalog in Flapse/Localizable.xcstrings Flapse/InfoPlist.xcstrings \
  Flapse/ArchiveExport.xcstrings Widgets/Localizable.xcstrings; do
  jq empty "$catalog" >/dev/null || fail "Geçersiz String Catalog: $catalog"
done
pass "String Catalog dosyaları geçerli"

required_permissions=(
  NSCameraUsageDescription
  NSFaceIDUsageDescription
  NSLocationWhenInUseUsageDescription
  NSMicrophoneUsageDescription
  NSPhotoLibraryAddUsageDescription
  NSPhotoLibraryUsageDescription
)
for key in "${required_permissions[@]}"; do
  grep -q "INFOPLIST_KEY_${key}" Flapse.xcodeproj/project.pbxproj \
    || fail "Eksik izin açıklaması: $key"
done
pass "Kullanılan korumalı kaynakların izin açıklamaları mevcut"

if grep -Rq "NSUserTrackingUsageDescription\|ATTrackingManager\|AdSupport" \
  Flapse Widgets Flapse.xcodeproj/project.pbxproj; then
  fail "Tracking/ATT referansı bulundu; App Privacy kararı yeniden incelenmeli"
fi
pass "Mevcut 1.0 kaynaklarında ATT/IDFA kullanımı yok"

product_ids=(
  com.ridvan.timelapse.pro.monthly
  com.ridvan.timelapse.pro.yearly
  com.ridvan.timelapse.pro.lifetime
)
for product_id in "${product_ids[@]}"; do
  grep -q "$product_id" Products.storekit || fail "StoreKit config ürünü eksik: $product_id"
  grep -q "$product_id" Flapse/Features/Store/StoreModels.swift \
    || fail "Kod ürünü eksik: $product_id"
done
pass "StoreKit config ve kod ürün kimlikleri eşleşiyor"

grep -q "AppStore.sync" Flapse/Features/Store/StoreService.swift \
  || fail "Restore senkron çağrısı bulunamadı"
grep -q "Satın alımları geri yükle" Flapse/Features/Store/PaywallView.swift \
  || fail "Paywall restore düğmesi bulunamadı"
pass "Satın alma geri yükleme akışı mevcut"

check_images() {
  local directory="$1"
  local expected_width="$2"
  local expected_height="$3"
  local found=0

  while IFS= read -r -d '' image; do
    found=1
    local width height alpha
    width="$(sips -g pixelWidth "$image" | awk '/pixelWidth/{print $2}')"
    height="$(sips -g pixelHeight "$image" | awk '/pixelHeight/{print $2}')"
    alpha="$(sips -g hasAlpha "$image" | awk '/hasAlpha/{print $2}')"
    [[ "$width" == "$expected_width" && "$height" == "$expected_height" ]] \
      || fail "Yanlış screenshot ölçüsü: $image (${width}x${height})"
    [[ "$alpha" == "no" ]] || fail "Screenshot alfa içeriyor: $image"
  done < <(find "$directory" -maxdepth 1 -type f -name '*.png' -print0)

  [[ "$found" == 1 ]] || fail "Screenshot bulunamadı: $directory"
}

check_images AppStoreScreenshots/6.9-inch/tr 1320 2868
check_images AppStoreScreenshots/13-inch/tr 2064 2752
pass "6.9 inç iPhone ve 13 inç iPad screenshot ölçüleri/alfa durumu doğru"

icon="Flapse/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
icon_width="$(sips -g pixelWidth "$icon" | awk '/pixelWidth/{print $2}')"
icon_height="$(sips -g pixelHeight "$icon" | awk '/pixelHeight/{print $2}')"
icon_alpha="$(sips -g hasAlpha "$icon" | awk '/hasAlpha/{print $2}')"
[[ "$icon_width" == 1024 && "$icon_height" == 1024 && "$icon_alpha" == no ]] \
  || fail "App icon 1024x1024 ve alfasız değil"
pass "App icon 1024x1024 ve alfasız"

for url in \
  https://ozcanr17.github.io/Flapse/privacy/ \
  https://ozcanr17.github.io/Flapse/support/; do
  status="$(curl -L -sS -o /dev/null -w '%{http_code}' --max-time 20 "$url")"
  [[ "$status" == 200 ]] || fail "Yasal/destek URL erişilemiyor: $url ($status)"
done
pass "Privacy ve support URL'leri erişilebilir"

valid_cloud_scope() {
  grep -Fq 'Flapse does not sync the original video clip files or rendered timelapse files.' <<< "$1" &&
    grep -Fq 'Flapse, orijinal video klipleri veya oluşturulan timelapse video dosyalarını eşitlemez.' <<< "$1"
}

valid_cloud_scope "$(<docs/privacy/index.html)" || fail "Gizlilik politikasında TR/EN video eşitleme kapsamı eksik"
pass "Yerel gizlilik politikası, video dosyalarının eşitlenmediğini iki dilde açıklıyor"

if live_policy="$(curl -fsSL --max-time 20 https://ozcanr17.github.io/Flapse/privacy/)" && valid_cloud_scope "$live_policy"; then
  pass "Canlı gizlilik politikası video eşitleme kapsamıyla uyumlu"
elif [[ "${1:-}" == --require-live-policy ]]; then
  fail "Güncel gizlilik politikası canlıya alınmadan gönderim yapma"
else
  echo "WARN: Canlı gizlilik politikası güncel değil; Pages yayınından sonra --require-live-policy ile doğrula" >&2
fi

echo
echo "Otomatik preflight başarılı. CloudKit Production, App Store Connect IAP/metadata,"
echo "müzik lisansları ve gerçek cihaz TestFlight kontrolleri yine manuel tamamlanmalıdır."
