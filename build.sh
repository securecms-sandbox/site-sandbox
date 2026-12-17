#!/usr/bin/env bash
# SecureCMS の配信 API からお知らせを読み、静的なページを $SITE_OUT に書く（プレビューのビルドの例）。
# 決まりは .github/workflows/securecms-preview.yml の先頭を参照。
set -euo pipefail
: "${SECURECMS_URL:?}" "${SECURECMS_TOKEN_FILE:?}" "${SECURECMS_REVISION_FILE:?}" "${SITE_OUT:?}"

query="limit=1000"
[ -n "${SECURECMS_CHANGE:-}" ] && query="$query&change=$SECURECMS_CHANGE"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# 一覧は1回の要求で読むので、リビジョンは1つだけ（ヘッダーの値を書く）。
curl -sS --fail-with-body -D "$tmp/headers" -o "$tmp/news.json" \
  -H "Authorization: Bearer $(cat "$SECURECMS_TOKEN_FILE")" "$SECURECMS_URL/api/v1/news?$query"
rev=$(tr -d '\r' < "$tmp/headers" | awk -F': ' 'tolower($1)=="securecms-content-revision"{print $2}')
[[ "$rev" =~ ^[0-9]+$ ]] || { echo "リビジョンのヘッダーがありません"; exit 1; }
printf '%s' "$rev" > "$SECURECMS_REVISION_FILE"

# 確かめのための分岐（SecureCMS の spec の完了の基準のデモ6と8）。題に決まった文字列があるときだけ働く。
if jq -e '[.contents[].title] | any(contains("[ビルド失敗の確認]"))' "$tmp/news.json" >/dev/null; then
  echo "確かめのため、ビルドを失敗させます（題に [ビルド失敗の確認] があります）"
  exit 1
fi

mkdir -p "$SITE_OUT/news"
cp index.html "$SITE_OUT/"
page() { # $1: タイトル、標準入力: 本文の HTML
  printf '<!doctype html>\n<html lang="ja">\n<head><meta charset="utf-8"><title>%s</title>\n' "$1"
  printf '<style>body{font-family:sans-serif;max-width:720px;margin:40px auto;line-height:1.7}li{margin:.4em 0}time{color:#666;margin-right:1em}</style></head>\n<body>\n'
  cat
  printf '</body>\n</html>\n'
}
jq -r '"<h1>お知らせ</h1>\n<ul>", (.contents | sort_by(.published_on) | reverse | .[] |
  "<li><time>\(.published_on[0:10] | @html)</time><a href=\"\(.id | @uri).html\">\(.title | @html)</a></li>"), "</ul>"' \
  "$tmp/news.json" | page "お知らせ" > "$SITE_OUT/news/index.html"
jq -c '.contents[]' "$tmp/news.json" | while read -r n; do
  id=$(jq -r .id <<<"$n")
  [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "お知らせの id が想定と違います"; exit 1; }
  if jq -e '.title | contains("[移動の確認]")' <<<"$n" >/dev/null; then
    # 撮影のページから、手元のサーバーとメタデータのアドレスに移ろうとするページ（画像に写らないことを確かめる）。
    printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=http://169.254.169.254/latest/meta-data/">' \
      '<script>location.href = "http://127.0.0.1:8811/review";</script></head><body><h1>移動の確認</h1></body></html>' > "$SITE_OUT/news/$id.html"
    continue
  fi
  jq -r '"<p><a href=\"index.html\">お知らせの一覧</a></p>\n<h1>\(.title | @html)</h1>\n<p><time>\(.published_on[0:10] | @html)</time></p>\n<p>\(.body | @html)</p>"' <<<"$n" \
    | page "$(jq -r '.title | @html' <<<"$n")" > "$SITE_OUT/news/$id.html"
done
