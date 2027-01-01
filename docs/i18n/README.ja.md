# LumaView

<p align="center"><img src="docs/promotion/lumaview-overview-ja.webp" width="790" alt="LumaView — 写真を閲覧。 フォルダを開くだけ。 画像の閲覧、EXIF の確認、PDF の表示。"></p>

**軽量で使いやすい、Mac ネイティブ画像ビューア。**

画像やフォルダを開いて、矢印キーで画像を閲覧。よく使う操作もすぐ手元に。

**LumaView 2.0.1 をダウンロード** — [Apple Silicon 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-AppleSilicon-Notarized.dmg) · [Intel 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-Intel-Notarized.dmg) · [公式サイト](https://ixiehao.github.io/LumaView/ja/) · [English](README.md) · [简体中文](docs/i18n/README.zh-CN.md) · [変更履歴](docs/CHANGELOG.md)

macOS 12 以降 · Apple Silicon / Intel 別のインストーラ · 各約 2 MB

Apple メニュー → **「この Mac について」**で確認できます。M シリーズのチップなら Apple Silicon、Intel プロセッサなら Intel を選んでください。

## LumaView と LumaxView

LumaView は、デジタル画像の明るさを表す Luma と、見ることや鑑賞することを意味する View を組み合わせた名前です。LumaxView は、その理念に探求、機能の拡張、そして無限の可能性を象徴する X を加えた名前です。LumaView は GitHub で配布する従来のオープンソースブランド、LumaxView は Mac App Store 版のブランドです。両者は同じソースコードを共有し、すべての Mac ユーザーに軽快でスムーズな、洗練された画像閲覧体験を届けることを目指しています。

*光と影に、もっと可能性を。*

[LumaxView のブランドについて](https://github.com/ixiehao/LumaxView)

## 実際の画面

| ファイルを開く | フォルダ内を閲覧 |
| --- | --- |
| ![「ファイルまたはフォルダを開く」ボタンがある LumaView のネイティブ歓迎画面](website/assets/lumaview-welcome-ja.webp) | ![フォルダ内の位置と前後移動の操作を表示した LumaView の画像閲覧画面](website/assets/lumaview-browse.webp) |

## 主な機能

- **フォルダ内を閲覧** — Finder から開く、ファイルやフォルダを選ぶ、またはドラッグ＆ドロップ。`←` / `→` で前後の画像に移動できます。
- **細部を確認** — ウインドウに合わせる、拡大・縮小、パン、回転、プリント、埋め込み EXIF の表示に対応します。
- **アニメーションと PDF** — GIF とアニメーション WebP を再生。PDF は `↑` / `↓` でページをめくり、読んでいた位置を保持します。
- **画像を比較** — 複数のウインドウを開き、それぞれの拡大率と閲覧位置を保持できます。
- **Mac のために** — ネイティブ SwiftUI、7 言語、ライト・ダーク・システムの外観、標準アプリの設定に対応します。

## 対応形式

- **画像：** JPEG（`.jpg`、`.jpeg`）、PNG、HEIC / HEIF、GIF、WebP、TIFF（`.tif`、`.tiff`）、BMP、ICO、ICNS、JPEG 2000（`.jp2`、`.j2k`）。GIF とアニメーション WebP を再生できます。
- **カメラ RAW：** `.raw`、DNG、CR2、NEF、ARW、ORF、RW2 など、macOS が対応する形式。
- **書類：** 複数ページの PDF と Sketch（`.sketch`）書類の埋め込みプレビュー。
- **システム依存：** AVIF、JPEG XL（`.jxl`）など、macOS が認識する画像形式。

デコードの可否は macOS のバージョン、システムの対応状況、ファイル自体によって異なります。拡張子を認識しても、すべてのファイルを開けるとは限りません。Sketch はプレビュー表示のみで、レイヤー編集には対応しません。

## インストール

1. [Apple Silicon 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-AppleSilicon-Notarized.dmg)または [Intel 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-Intel-Notarized.dmg)の DMG をダウンロードします。
2. 開いた DMG から **LumaView.app** を **アプリケーション** フォルダへドラッグします。
3. 「アプリケーション」から LumaView を開きます。画像を直接開く場合は、Finder で画像を右クリックし、「このアプリケーションで開く」→ **LumaView** を選びます。

手動で確認するには「ヘルプ → アップデートを確認…」を選びます。新しいバージョンが見つかると、**「新バージョンを表示」**でリリースページを開き、現在のウインドウはそのまま残ります。アプリを置き換える前に `⌘Q` で終了するか、更新ダイアログの**「ダウンロードへ進んで終了」**を選んでください。

### 署名と初回起動

LumaView 2.0.1 の Apple Silicon 版と Intel 版のインストーラは Developer ID で署名し、Apple の公証を受けています。macOS がダウンロードしたアプリを開くか確認した場合は **「開く」** を選択してください。

開発元を検証できない、またはアプリが破損していると表示される場合は、[GitHub Releases](https://github.com/ixiehao/LumaView/releases/latest) から最新版をダウンロードし直すか、[問題を報告](https://github.com/ixiehao/LumaView/issues)してください。[Apple の案内](https://support.apple.com/ja-jp/102445)も参照できます。以前の ad-hoc 署名版については、[1.3.13 のインストールガイド](https://github.com/ixiehao/LumaView/blob/v1.3.13/README.ja.md#初回起動がブロックされる場合)をご覧ください。

### LumaView を標準の画像ビューアにする

Finder で画像を選択 → `⌘I` → 「このアプリケーションで開く」で **LumaView** を選択 → 「すべてを変更…」をクリックします。

DMG はインストーラです。DMG を取り出しても LumaView や画像は削除されません。アンインストールする場合は、LumaView を終了してから「アプリケーション」の `LumaView.app` をゴミ箱へ移動してください。

## ショートカット

| 操作 | ショートカット |
| --- | --- |
| LumaView を終了 | `⌘ Q` |
| 現在のウインドウを閉じる | `⌘ W` |
| 設定 | `⌘ ,` |
| ファイルやフォルダを開く | `⌘ O` |
| 新規ウインドウで開く | `⌘ ⇧ O` |
| PDF の前 / 次のページ | `↑` / `↓` または `Page Up` / `Page Down` |
| 画像情報を表示 | `⌘ I` |
| ファイル情報を常に表示 | `⌃ ⌘ I` |
| フルスクリーンを切り替える | `⌃ ⌘ F` |
| 前の画像 / 次の画像 | `←` / `→` |
| 拡大 / 縮小 | `⌘ +`（または `⌘ =`）/ `⌘ -` |
| 画像をウインドウに合わせる | `⌘ 0` |
| 左 / 右に回転 | `⌘ [` / `⌘ ]` |
| Finder で表示 | `⌘ ⇧ R` |
| 現在の画像をプリント | `⌘ P` |
| 現在のファイルをゴミ箱に移動 | `Delete`（初回は確認あり） |

複数ページの PDF は、ページ番号をクリックするか、「ブラウズ → ページに移動…」を選べます。

## ソースからビルド

ビルドには[開発ガイド](docs/DEVELOPMENT.md)に記載の macOS / Xcode 環境を使用してください。ビルドしたアプリは、macOS 12 以降の Apple Silicon および Intel 搭載 Mac で動作します。

```sh
open LumaView.xcodeproj
# LumaView スキームを選び、⌘R を押します。
```

Pull Request を作成する前に、次を実行してください。

```sh
./Scripts/validate-project.sh
```

リリースのパッケージ作成、手動 QA、性能ベースラインは、[リリースガイド](docs/RELEASE.md)、[QA ガイド](docs/QA.md)、[性能ベースライン](docs/PERFORMANCE_BASELINE.md)に記載しています。

## フィードバックと貢献

問題を見つけた、またはアイデアがある場合は、構造化された[バグ報告](https://github.com/ixiehao/LumaView/issues/new?template=bug_report.yml)または[機能リクエスト](https://github.com/ixiehao/LumaView/issues/new?template=feature_request.yml)を利用してください。開発への協力については[コントリビューションガイド](docs/CONTRIBUTING.md)、ローカルデータの取り扱いについては[プライバシー](docs/PRIVACY.md)、脆弱性の報告については[セキュリティ](docs/SECURITY.md)を参照してください。

LumaView は [MIT License](LICENSE) で提供しています。Tabler アイコンの帰属は [THIRD-PARTY-NOTICES.md](docs/THIRD-PARTY-NOTICES.md) に記載しています。

## 開発・保守ドキュメント

[ドキュメント一覧](docs/README.md) · [開発と検証](docs/DEVELOPMENT.md) · [公式サイトの保守](docs/WEBSITE.md)。

公式サイトのソースは `website/` に、開発・保守ドキュメントは `docs/` に置いています。
