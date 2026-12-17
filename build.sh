#!/usr/bin/env bash
# SecureCMS の配信 API からお知らせを読み、サンプル精機株式会社（架空）のサイトを $SITE_OUT に書く。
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

mkdir -p "$SITE_OUT/news" "$SITE_OUT/img"
cp style.css "$SITE_OUT/"
cp img/*.jpg "$SITE_OUT/img/"

# CSS は style.css だけに書く。SecureCMS はサイトに style-src 'self' の CSP を付けるので、<style> も style 属性も効かない。
head_html() { # $1: タイトル
  cat <<EOF
<!doctype html>
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$1</title>
<link rel="stylesheet" href="/style.css">
</head>
<body>
<header class="site-header"><div class="wrap">
  <a class="logo" href="/"><span class="logo-mark"></span><span>サンプル精機<small>SAMPLE SEIKI</small></span></a>
  <nav class="nav"><a href="/#business">事業紹介</a><a href="/#numbers">数字で見る</a><a href="/news/">お知らせ</a><a class="btn" href="/#contact">お問い合わせ</a></nav>
</div></header>
EOF
}
foot_html() {
  cat <<'EOF'
<footer class="site-footer">
  <div class="wrap">
    <div><a class="logo" href="/"><span class="logo-mark"></span><span>サンプル精機株式会社</span></a>
      <p>〒100-0000 東京都千代田区サンプル町1-2-3<br>TEL 03-0000-0000（平日 9:00〜17:30）</p></div>
    <div><h4>事業</h4><ul><li><a href="/#business">精密部品加工</a></li><li><a href="/#business">計測・品質保証</a></li><li><a href="/#business">ユニット組立</a></li></ul></div>
    <div><h4>会社</h4><ul><li><a href="/news/">お知らせ</a></li><li><a href="/#numbers">数字で見る</a></li><li><a href="/#contact">お問い合わせ</a></li></ul></div>
  </div>
  <div class="copy">© Sample Seiki Co., Ltd. このサイトは SecureCMS の確かめ用の架空の会社のサイトです。</div>
</footer>
</body>
</html>
EOF
}
# お知らせの行（新しい順）。$1: 件数の上限（空ならすべて）
news_rows() {
  jq -r --arg n "${1:-}" '.contents | sort_by(.published_on) | reverse | (if $n == "" then . else .[:($n|tonumber)] end) | .[] |
    "<li><a href=\"/news/\(.id | @uri).html\"><time>\(.published_on[0:10] | gsub("-"; ".") | @html)</time><span class=\"title\"><span class=\"badge\">お知らせ</span>\(.title | @html)</span><span class=\"arrow\">→</span></a></li>"' \
    "$tmp/news.json"
}

# トップ
{
  head_html "サンプル精機株式会社 | 精密部品加工・計測・ユニット組立"
  cat <<'EOF'
<section class="hero"><div class="wrap"><div class="hero-copy">
  <span class="eyebrow">PRECISION, SINCE 1968</span>
  <h1>1000分の1ミリの精度で、<br>ものづくりの明日を支える。</h1>
  <p>サンプル精機は、精密部品の加工から計測、ユニットの組立までを一貫して担う部品メーカーです。半導体、医療、ロボットの現場に、確かな品質を届けています。</p>
  <div class="hero-actions"><a class="btn" href="#business">事業を見る</a><a class="btn btn-ghost" href="#contact">相談する</a></div>
</div></div></section>
<section class="stats" id="numbers"><div class="wrap">
  <div class="stat"><b>±1μm</b><span>加工の公差</span></div>
  <div class="stat"><b>58年</b><span>創業からの年数</span></div>
  <div class="stat"><b>320社</b><span>取引先</span></div>
  <div class="stat"><b>99.98%</b><span>出荷品質（良品率）</span></div>
</div></section>
<section class="section alt" id="business"><div class="wrap">
  <div class="section-head"><div><span class="eyebrow">BUSINESS</span><h2>事業紹介</h2></div></div>
  <div class="cards">
    <article class="card"><img src="/img/biz-machining.jpg" alt="アルミの部品を削る CNC の工具"><div class="body"><span class="no">01</span><h3>精密部品加工</h3><p>5軸の CNC マシニングセンタで、アルミからチタンまで、複雑な形状を高い精度で削り出します。</p></div></article>
    <article class="card"><img src="/img/biz-inspection.jpg" alt="三次元測定機で部品を計測するようす"><div class="body"><span class="no">02</span><h3>計測・品質保証</h3><p>恒温室の三次元測定機で全数を計測し、検査の記録をロットごとにお渡しします。</p></div></article>
    <article class="card"><img src="/img/biz-assembly.jpg" alt="手袋をした手で小さなユニットを組み立てるようす"><div class="body"><span class="no">03</span><h3>ユニット組立</h3><p>加工した部品を、クリーンな環境でユニットに組み上げ、動作の確認まで行って出荷します。</p></div></article>
  </div>
</div></section>
<section class="section"><div class="wrap">
  <div class="section-head"><div><span class="eyebrow">NEWS</span><h2>お知らせ</h2></div><a class="more" href="/news/">一覧を見る →</a></div>
  <ul class="news-list">
EOF
  news_rows 4
  cat <<'EOF'
  </ul>
</div></section>
<section class="section alt" id="contact"><div class="wrap">
  <div class="cta"><div><h2>試作1個から、量産まで。</h2><p>図面がなくても、まずはご相談ください。2営業日以内にご連絡します。</p></div><a class="btn" href="/news/">お問い合わせ</a></div>
</div></section>
EOF
  foot_html
} > "$SITE_OUT/index.html"

# お知らせの一覧
{
  head_html "お知らせ | サンプル精機株式会社"
  printf '%s\n' '<section class="page-head"><div class="wrap"><div class="crumbs"><a href="/">トップ</a> / お知らせ</div><h1>お知らせ</h1></div></section>' \
    '<section class="section"><div class="wrap"><ul class="news-list">'
  news_rows
  printf '%s\n' '</ul></div></section>'
  foot_html
} > "$SITE_OUT/news/index.html"

# お知らせの詳細
jq -c '.contents[]' "$tmp/news.json" | while read -r n; do
  id=$(jq -r .id <<<"$n")
  [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "お知らせの id が想定と違います"; exit 1; }
  if jq -e '.title | contains("[移動の確認]")' <<<"$n" >/dev/null; then
    # 撮影のページから、手元のサーバーとメタデータのアドレスに移ろうとするページ（画像に写らないことを確かめる）。
    printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=http://169.254.169.254/latest/meta-data/">' \
      '<script>location.href = "http://127.0.0.1:8811/review";</script></head><body><h1>移動の確認</h1></body></html>' > "$SITE_OUT/news/$id.html"
    continue
  fi
  title=$(jq -r '.title | @html' <<<"$n")
  {
    head_html "$title | サンプル精機株式会社"
    jq -r '"<section class=\"page-head\"><div class=\"wrap\"><div class=\"crumbs\"><a href=\"/\">トップ</a> / <a href=\"/news/\">お知らせ</a></div><h1>\(.title | @html)</h1><time>\(.published_on[0:10] | gsub("-"; ".") | @html)</time></div></section>\n<article class=\"article\"><p>\(.body | @html)</p><a class=\"back\" href=\"/news/\">← お知らせの一覧へ</a></article>"' <<<"$n"
    foot_html
  } > "$SITE_OUT/news/$id.html"
done
