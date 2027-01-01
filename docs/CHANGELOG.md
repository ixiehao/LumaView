# Changelog

All notable user-facing changes are recorded here. Version numbers follow
`MAJOR.MINOR.PATCH`; a release tag must be `vX.Y.Z` and match the app's
marketing version.

## 2.0.1 — 2026-12-29

### English

- Fixed oversized Image Information popovers and clipped translations, especially on Intel Macs. Long metadata can now be scrolled on small screens.
- Position Image Information below the toolbar instead of covering the information button.
- Restore Command-Q and route viewer keyboard shortcuts through the owning AppKit window, including Command-= for zooming in.
- Keep Image Information open while a folder finishes indexing, and show bundled preview dimensions for Sketch documents.
- Handle invalid update responses without incorrectly reporting that the app is up to date.
- Reject files with a PDF extension but no PDF header before opening them in Core Graphics, preventing a potential crash.

### 简体中文

- 修复 Intel Mac 等环境下图片信息浮窗尺寸异常和多语言文字被遮挡的问题。小屏幕上可滚动查看较长的图片信息。
- 调整图片信息浮窗的位置，从工具栏下方弹出，避免遮挡信息按钮。
- 修复 ⌘Q 无法退出，并统一看图快捷键的原生窗口路由；⌘= 也可用于放大。
- 修复目录索引完成时图片信息可能被误关闭的问题，并显示 Sketch 文档内嵌预览的尺寸。
- 修复异常更新响应被误判为当前版本已是最新版的问题。
- 打开 PDF 前检查文件头，避免非 PDF 内容被错误识别后触发系统解码崩溃。

### 日本語

- Intel Mac などで画像情報ポップオーバーが大きくなりすぎたり、翻訳された文字が隠れたりする問題を修正しました。小さな画面でも長い画像情報をスクロールできます。
- 画像情報ポップオーバーをツールバーの下に表示し、情報ボタンを覆わないように修正しました。
- ⌘Q で終了できるように修正し、画像操作のショートカットを AppKit ウインドウ経由に統一しました。⌘= でも拡大できます。
- フォルダの索引作成中も画像情報を維持し、Sketch 書類の内蔵プレビューのサイズを表示するように修正しました。
- 更新情報が不正な場合に最新版と誤って表示する問題を修正しました。
- PDF の拡張子を持つファイルのヘッダーを確認し、PDF 以外の内容によるシステムのデコード時のクラッシュを防ぎます。

## 2.0.0 — 2026-12-28

### English

- First release signed with Developer ID and notarized by Apple, with a simpler first-launch experience on macOS.
- The notarized Intel installer and SHA-256 checksum are available. The Apple Silicon installer is undergoing Apple notarization.

### 简体中文

- 首个采用 Developer ID 签名并通过 Apple 公证的正式版本，简化 macOS 首次安装与启动体验。
- Intel 正式签名公证版和 SHA-256 校验文件已发布，Apple Silicon 安装包公证中。

### 日本語

- Developer ID 署名と Apple の公証に対応した初の正式版です。macOS で初回起動しやすくなりました。
- Intel 版の公証済みインストーラと SHA-256 チェックサムを公開しました。Apple Silicon 版は公証処理中です。

## 1.3.13 — 2026-12-22

### English

- Browsing photos is smoother. The next image and window size update together, fixing white flashes and a second resize.

### 简体中文

- 连续切图更顺滑。新图与窗口尺寸同步更新，修复闪白和二次跳动。

### 日本語

- 画像をすばやく切り替える際の白いちらつきと、ウインドウサイズの二段階の変化を修正しました。

## 1.3.12 — 2026-12-19

### English

- New About window showing the app icon, version and build number, with links to the website, source code, issue tracker and developer, offline copies of the LumaView and Tabler Icons license texts, and a Copy Version button.

### 简体中文

- 全新「关于」窗口：显示应用图标、版本与构建号，提供官网、源码、问题反馈与开发者链接，可离线查看 LumaView 与 Tabler Icons 许可全文，并支持复制版本信息。

### 日本語

- 「LumaView について」ウインドウを刷新しました。アプリアイコン、バージョンとビルド番号を表示し、公式サイト・ソースコード・問題報告・開発者へのリンク、LumaView と Tabler Icons のライセンス全文を同梱してオフラインで確認できます。バージョン情報をコピーすることもできます。

## 1.3.11 — 2026-12-12

### English

- Keep rotation controls accessible in narrow windows.
- Include license notices in both Mac installers.

### 简体中文

- 修复窄窗口中旋转按钮难以操作的问题。
- 两种 Mac 安装包均附带许可说明。

### 日本語

- 幅の狭いウインドウでも回転操作を使いやすくしました。
- 両方の Mac インストーラにライセンス情報を同梱しました。

## 1.3.10 — 2026-12-10

### English

- Image Information (⌘I) can display shutter counts for supported Canon CR3 and Sony ARW originals.
- Resize image windows freely and see sharper zoomed detail in long PNG and JPEG images.

### 简体中文

- 图片信息（⌘I）支持查看部分佳能 CR3 和索尼 ARW 原片的快门次数。
- 图片窗口可自由调整宽高，长幅 PNG 和 JPEG 放大后更清晰。

### 日本語

- 画像情報（⌘I）で、対応するキヤノン CR3 とソニー ARW の撮影原本のシャッター回数を表示できます。
- 画像ウインドウの幅と高さを自由に変更でき、縦長や横長の PNG・JPEG を拡大したときも鮮明に表示できます。

## 1.3.8 — 2026-12-08

### English

- Image Information (⌘I) shows the shutter count when recorded in a Nikon photo.

### 简体中文

- 图片信息（⌘I）可查看尼康照片中记录的快门次数。

### 日本語

- 画像情報（⌘I）で、ニコンの写真に記録されたシャッター回数を確認できます。

## 1.3.7 — 2026-12-07

### English

- Open large groups of files in batches, with a notice while new windows are opening. File checks run in the background.
- Prepare the next image or PDF page in your browsing direction when resources allow. LumaView can share ongoing renders for the same image or page at the same size and frees cached images under memory pressure.
- Decode animated GIF and WebP frames in the background. Show a still frame when macOS Reduce Motion is enabled.
- Before moving a file to Trash, LumaView checks whether it changed after the preview loaded. If it changed, LumaView refreshes the preview for review.

### 简体中文

- 批量打开大量文件时分批创建窗口，并显示开启提示。文件检查在后台进行。
- 资源允许时，沿浏览方向预先准备下一张图片或下一页 PDF。同一图片或 PDF 页在相同尺寸下可共用正在进行的渲染，内存紧张时会释放图片缓存。
- 在后台解码 GIF 和动态 WebP。开启 macOS「减弱动态效果」时显示静态画面。
- 移到废纸篓前，LumaView 会检查文件在预览加载后是否发生变化。如果文件已变化，会先刷新预览供你确认。

### 日本語

- 多数のファイルを開くときは、ウインドウを順次開いて進行中の案内を表示します。ファイルの確認はバックグラウンドで行います。
- リソースに余裕があるときは、閲覧方向に沿って次の画像や PDF ページを先読みします。同じ画像やページを同じサイズで描画する処理を共有し、メモリが不足すると画像キャッシュを解放します。
- アニメーション GIF と WebP をバックグラウンドでデコードします。macOS の「視差効果を減らす」が有効な場合は静止画を表示します。
- ゴミ箱に移動する前に、プレビューの読み込み後にファイルが変更されていないか確認します。変更があれば、確認できるようにプレビューを更新します。

## 1.3.6 — 2026-12-02

### English

- Open files or folders with `⌘O` and browse large folders faster.
- View image information with `⌘I` and jump directly to a PDF page.
- View new releases while keeping your windows open.
- Follow the system language or open the localized website from About.

### 简体中文

- `⌘O` 可打开文件或文件夹，大文件夹翻图更快。
- `⌘I` 查看图片信息，PDF 可直接跳到指定页。
- 查看新版本时保留正在浏览的窗口。
- 界面可跟随系统语言，「关于」可打开对应语言的官网。

### 日本語

- `⌘O` でファイルやフォルダを開けます。画像が多いフォルダの表示を高速化しました。
- `⌘I` で画像情報を表示し、PDF は指定のページへ移動できます。
- ウインドウを開いたまま新バージョンの情報を確認できます。
- システムの言語設定に従い、「このアプリについて」から対応言語の公式サイトを開けます。

## 1.3.5 — 2026-11-20

### English

- Open the download page and quit for easier upgrades; installer reminders in seven languages.
- Add a 0.8-second interval between deletions to prevent accidental rapid removal.

### 中文

- 新增“前往下载并退出”，安装包补充七语言升级提示。
- 连续删除间隔 0.8 秒，减少误删。

### 日本語

- ダウンロードページを開いて終了する更新操作と、インストーラの7言語の案内を追加。
- 誤操作を防ぐため、削除の間隔を0.8秒に設定。

## 1.3.4 — 2026-11-20

### English

- Press Delete to move the current file to Trash, with confirmation on first use.

### 中文

- 按 Delete 将当前文件移到废纸篓，首次使用会提示。

### 日本語

- Delete キーで現在のファイルをゴミ箱に移動。初回は確認を表示します。

## 1.3.3 — 2026-11-18

### English

- Improved update checks when the GitHub API is unavailable.

### 中文

- 改善 GitHub API 不可用时的更新检查。

### 日本語

- GitHub API を利用できない場合のアップデート確認を改善しました。

## 1.3.2 — 2026-11-18

### English

- Play animated GIF and WebP images.

### 中文

- 支持播放 GIF 和动态 WebP 图片。

### 日本語

- GIF とアニメーション WebP の再生に対応しました。

## 1.3.1 — 2026-11-07

### English

- Separate, smaller installers for Apple Silicon and Intel Macs.
- More reliable browsing, including reopening edited files and keeping full-screen images visible while sharing a window.
- Fit printed images to the printable area without unnecessary margins, while preserving the full image and its rotation.

### 中文

- Apple Silicon 与 Intel 分别提供更小的安装包。
- 改善图片浏览稳定性，修复重开已编辑图片及全屏共享时画布消失的问题。
- 打印按可打印区域适配，去除多余留白，保留完整图片与旋转方向。

### 日本語

- Apple Silicon と Intel 向けに、より小さなインストーラを個別に用意しました。
- 画像表示の安定性を改善し、編集済み画像の再表示と、ウインドウ共有中にフルスクリーンの画像が消える問題を修正しました。
- 画像全体と回転方向を保ちながら印刷可能領域に合わせ、余分な余白をなくしました。

## 1.3.0 — 2026-10-26

### English

- Keep zoom and rotation when turning PDF pages; automatically fade the information overlay while reading.
- Print images and PDF pages in their displayed rotation, and open multiple dropped files in separate windows.
- Clarify preview failures and default-app copies, and show progress and results for manual update checks.

- Lower the minimum system version to macOS 12 Monterey, with a universal build for Intel and Apple Silicon.
- Browse multi-page PDFs with page controls, ↑ / ↓ or Page Up / Page Down. The window follows each page's proportions; Image Information and printing use the current page.
- Return to the last-read PDF page after switching files in the same window.
- Redesign Settings with native General and Default Applications tabs. Choose common image formats or PDF to open with LumaView by default.
- Fix PDF Up / Down navigation on Monterey by handling page keys in the document window.
- Add French, Russian, Spanish, and Korean. English appears first in both language selectors; existing language preferences are preserved.
- Replace both rotation icons with clearer directional arrows from Tabler Icons.
- Keep native menu translations and the full-screen shortcut working after menu updates.
- Update existing error messages when the language changes, and avoid showing a preview failure while a window is paused in the background.
- Refit the window when reopening an edited image at the same path, and size PDF previews to their page proportions.
- Correct fractional-second exposure values in Image Information and resume automatic update checks after a system clock rollback.

### 中文

- PDF 翻页保留缩放和旋转；阅读时底部信息自动淡出，也可保持显示。
- 打印采用当前旋转方向，批量拖入图片可分别打开窗口。
- 明确预览失败原因和默认应用副本，手动检查更新增加进度与结果反馈。

- 最低系统降至 macOS 12 Monterey，继续提供 Intel 与 Apple Silicon 通用版。
- 支持多页 PDF，通过页码控件、↑ / ↓ 或 Page Up / Page Down 翻页。窗口适应各页比例，信息面板显示当前页信息，并可打印当前页。
- 在同一窗口切换文件后返回 PDF，继续阅读上次的页码。
- 设置窗口改为原生“通用”和“默认应用”分页，可按常见图片格式或 PDF 设置默认打开方式。
- 修复 Monterey 上 PDF 上下键翻页不生效的问题，由文档窗口直接处理页面按键。
- 新增法语、俄语、西班牙语和韩语；菜单与设置中的 English 均置于首位，保留已有语言偏好。
- 更换一对方向更清晰的 Tabler 旋转图标。
- 修复菜单刷新后原生菜单译文丢失、全屏快捷键失效的问题。
- 切换语言时同步更新已有错误提示；后台暂停画布时不再误显示预览失败。
- 同路径图片编辑后重新打开时，窗口适配新尺寸；PDF 预览按页面比例显示。
- 修正图片信息中的小数秒曝光值，以及系统时间回拨后自动更新检查不运行的问题。

### 日本語

- PDF のページを切り替えても拡大率と回転を保持します。閲覧中は情報表示が自動的に消え、常時表示も選べます。
- 表示中の向きでプリントでき、複数のファイルをドロップすると個別のウインドウで開きます。
- プレビューできない理由や別のアプリのコピーを明示し、アップデート確認の進行状況と結果を表示します。

- 対応する最小 OS を macOS 12 Monterey に変更しました。Intel と Apple Silicon に対応するユニバーサルビルドを提供します。
- 複数ページの PDF に対応しました。ページ操作ボタン、↑ / ↓、Page Up / Page Down で移動でき、ウインドウは各ページの縦横比に合わせて調整されます。情報表示とプリントも現在のページに対応します。
- 同じウインドウで別のファイルに切り替えてから PDF に戻ると、最後に開いていたページから読み続けられます。
- 設定をネイティブの「一般」と「デフォルトのアプリ」タブに整理しました。一般的な画像形式や PDF を LumaView で開くよう設定できます。
- Monterey で PDF の上下矢印キーが効かない問題を修正し、書類ウインドウでページ操作キーを直接処理するようにしました。
- フランス語、ロシア語、スペイン語、韓国語を追加。言語メニューと設定では English を先頭に表示し、選択済みの言語は維持します。
- 回転方向が分かりやすい Tabler Icons のアイコンに変更しました。
- メニュー更新後に翻訳が元に戻る問題と、フルスクリーンのショートカットが使えなくなる問題を修正しました。
- 言語を変更すると表示中のエラーメッセージも切り替わります。バックグラウンドで画像表示を一時停止している間に、プレビュー失敗と表示される問題を修正しました。
- 同じパスの画像を編集後に開き直すと、新しいサイズに合わせてウインドウを調整します。PDF プレビューもページの縦横比に合わせて表示します。
- 画像情報の小数秒の露光時間を正しく表示し、システム時刻を戻した後も自動更新チェックが再開するよう修正しました。

## 1.2.9 — 2026-10-25

### English

- Keep the image visible during full-screen transitions and refit the window to its current rotation when leaving full screen.
- Fix stale Image Information results while browsing and improve access from the toolbar overflow menu.
- Keep explicitly opened hidden images selected and report folder access errors without closing the current image. Restore ⌘O after the last window closes.
- Tighten image-cache accounting and cancel unnecessary prefetching. Bound Sketch preview extraction by output size and time.

### 中文

- 修复全屏切换时画面被清空的问题，退出全屏后按当前旋转方向适配窗口。
- 修复切图后图片信息可能显示旧结果的问题，完善折叠工具栏中的信息按钮。
- 正确保留主动打开的隐藏图片；目录无法读取时显示原因并保留当前图片。关闭最后一个窗口后仍可用 ⌘O 打开文件。
- 优化图片缓存计费和预读取消，为 Sketch 预览解压设置大小与时间上限。

### 日本語

- フルスクリーンへの切り替え中に画像が消える問題を修正。フルスクリーンを終了すると、現在の回転方向に合わせてウインドウを調整します。
- 画像を切り替えた後に「画像情報」に古い結果が表示される問題を修正し、ツールバーの隠れた項目からも開けるよう改善しました。
- 直接開いた隠し画像の選択を維持し、フォルダを読み取れない場合も現在の画像を表示したままエラーを知らせます。最後のウインドウを閉じた後も ⌘O でファイルを開けます。
- 画像キャッシュの使用量計算と不要な先読みのキャンセルを改善。Sketch プレビューの展開に出力サイズと時間の上限を設けました。

## 1.2.8 — 2026-10-17

### English

- Show square and portrait images edge to edge, without blank strips beside the canvas.
- Fix a launch-time crash that could occur before macOS finished creating the application object.

### 中文

- 正方形和竖图贴合窗口两侧，不再留下白边。
- 修复 macOS 尚未完成应用初始化时可能发生的启动崩溃。

### 日本語

- 正方形や縦長の画像を左右の余白なく表示します。
- macOS がアプリケーションの初期化を終える前に発生することがあった起動時のクラッシュを修正しました。

## 1.2.7 — 2026-10-17

### English

- Match the window to the image canvas below the toolbar, removing the blank strips beside square and portrait images.

### 中文

- 窗口按工具栏下方的实际画布尺寸适配图片，去除正方形与竖图两侧的留白。

### 日本語

- ツールバー下の画像表示領域にウインドウを合わせ、正方形や縦長の画像の左右にできる余白をなくしました。

## 1.2.6 — 2026-10-17

### English

- Close Image Information when moving to another image, so EXIF never remains from the previous file.
- Resize the canvas and window after rotation, keeping the full image fitted to its new orientation.

### 中文

- 切换图片时自动关闭“图片信息”，避免保留上一张图片的 EXIF。
- 图片旋转后，画布与窗口会按新的方向调整，完整贴合画面。

### 日本語

- 前後の画像へ移動すると「画像情報」を閉じ、前の画像の EXIF が残らないようにしました。
- 画像を回転した後、キャンバスとウインドウが新しい向きに合わせて調整され、画像全体をぴったり表示します。

## 1.2.5 — 2026-10-17

### English

- Corrected the portable SHA-256 file shipped with the universal DMG so downloads can be verified directly.

### 中文

- 修正通用 DMG 附带的可移植 SHA-256 校验文件，下载后可直接校验。

### 日本語

- ユニバーサル DMG に添付するポータブルな SHA-256 チェックサムファイルを修正し、ダウンロード後に直接検証できるようにしました。

## 1.2.4 — 2026-10-17

### English

- Added an on-demand Image Information inspector for file facts and embedded EXIF data.
- Made each image window recalculate its canvas geometry when browsing so the full image stays visible without side rails.

### 中文

- 新增按需读取的“图片信息”面板，可查看文件信息与内嵌 EXIF 数据。
- 浏览上一张、下一张时，窗口会按当前图片重新计算画布尺寸，完整显示画面且不再留下左右留白。

### 日本語

- ファイル情報と埋め込み EXIF を必要なときだけ確認できる「画像情報」パネルを追加しました。
- 前後の画像へ移動したときにウインドウがキャンバスの寸法を再計算し、画像全体を表示して左右の余白を残さないようにしました。

## 1.2.3 — 2026-10-16

### English

- Added complete Japanese localization for the app, website, README, QA guidance, and release documentation.

### 中文

- 为应用、官网、README、QA 指引和发布文档补充完整日语本地化。

### 日本語

- アプリ、公式サイト、README、QA ガイド、リリース文書に日本語ローカライズを追加しました。

## 1.2.2 — 2026-10-15

- Added a universal macOS build with both Apple Silicon (`arm64`) and Intel (`x86_64`) slices.
- Updated build, packaging, mounted-DMG verification, installer, documentation, and release guidance to require and describe the universal artifact.

### 中文

- 新增同时支持 Apple Silicon（`arm64`）与 Intel（`x86_64`）的 macOS 通用版。
- 更新构建、打包、挂载后 DMG 校验、安装界面、文档与发布流程，统一要求并说明通用安装包。

### 日本語

- Apple Silicon（`arm64`）と Intel（`x86_64`）の両方に対応する macOS ユニバーサル版を追加しました。
- ビルド、パッケージ作成、DMG マウント後の検証、インストーラ画面、文書、リリース手順を更新し、ユニバーサルインストーラの要件と内容を統一しました。

## 1.2.1 — 2026-10-15

- Restored source-build compatibility with Xcode 15.4 by removing a Swift name-shadowing ambiguity in the canvas and explicitly selecting Darwin trigonometry for rotated bounds.
- Reworked Finder and window ownership: every selected file now receives one independent AppKit-owned document window, with no transient SwiftUI placeholder scene.
- Show the chosen image before its immediate folder is indexed; cancellation stops only the relevant window's scan or prefetch work.
- Replaced the shared decode cache with bounded global LRU caches, while each window owns and cancels only its own adjacent-image prefetch operations.
- Clear the prior render as soon as a new image is requested, preventing an old frame from appearing under a new file title.
- Bound Sketch preview extraction to a 64 MiB output limit and a four-second timeout, with cooperative cancellation of the archive process.
- Added a 1/4/8-window 5K synthetic baseline to the validation harness for RSS, first-image time, and navigation latency.
- Renamed the app-specific image-controls menu to Image / 图像 and preserved macOS Help instead of replacing it.
- Published the first Apple-silicon DMG through the documented transparent preview path, with a matching SHA-256 asset and non-notarized first-run guidance.

### English

- Added preview support for `.sketch` documents through the embedded page preview.
- Completed key-based English and Simplified Chinese localization with coverage tests.
- Added a native About panel plus a safe GitHub release checker with automatic, manual, available-update, and offline states.
- Rebuilt the DMG installer with original LumaView artwork, a clear drag-to-install flow, and reproducible Finder layout validation.
- Made standard macOS menu labels follow LumaView's selected language without replacing the system Help menu.
- Standardized the project with bilingual documentation, contributor, privacy, security, release, and CI records.

### 中文

- 通过读取文档内置页面预览，新增 `.sketch` 文件预览支持。
- 完成基于 key 的中英文资源库，并加入翻译完整性测试。
- 新增原生“关于”面板与安全的 GitHub 更新检查，涵盖自动检查、手动检查、有新版本和离线失败状态。
- 重制 DMG 安装界面：使用原创 LumaView 品牌插画、清晰拖拽引导，并加入可复现的 Finder 布局校验。
- 让 macOS 标准菜单完整跟随 LumaView 的语言选择，同时保留系统“帮助”菜单。
- 补齐双语文档、贡献、隐私、安全、发布和 CI 记录，使项目管理方式与同级项目一致。

### 日本語

- 埋め込みページプレビューを読み取り、`.sketch` 書類のプレビューに対応しました。
- key ベースの英語・簡体中国語リソースと、翻訳の完全性テストを整備しました。
- ネイティブの「LumaViewについて」パネルと安全な GitHub 更新確認を追加し、自動確認、手動確認、更新あり、オフライン失敗の状態を扱えるようにしました。
- オリジナルの LumaView ブランド画像、分かりやすいドラッグ＆ドロップ案内、再現可能な Finder レイアウト検証を備えた DMG インストーラを再構築しました。
- macOS の標準メニューを LumaView の選択言語に追従させつつ、システムの「ヘルプ」メニューを維持しました。
- 二言語の文書、コントリビューション、プライバシー、セキュリティ、リリース、CI の記録を整備し、同等プロジェクトと一貫した管理方式にしました。
