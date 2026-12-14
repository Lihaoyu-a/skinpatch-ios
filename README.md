# 皮肤换装 iOS App（SkinPatch）

把「选底包 → 选作者导出好的素材文件夹 → 打包成 ZIP」做成了 iPhone App 工程。
界面是 SwiftUI，换装引擎在 App 内置的 WKWebView 里跑 JavaScript（JSZip + canvas 缩放），规则与桌面版 `tools/skin_patch/skin_patch.py` 一致，默认映射表（中文角色名）已内置。

## 目录

```
skin_patch_ios/
├─ SkinPatch.xcodeproj/                 Xcode 工程
├─ SkinPatch/
│  ├─ SkinPatchApp.swift                App 入口
│  ├─ ContentView.swift                 界面：选底包/选文件夹/输入输出名/日志
│  ├─ PatcherWebView.swift              WKWebView 桥（把底包+素材传给 JS，收回 ZIP）
│  └─ Web/                              App 内置网页引擎（打包进 bundle）
│     ├─ patcher.html
│     ├─ jszip.min.js                   JSZip 3.10.2
│     └─ skin_patch.js                  换装规则 + 解析 + 图片缩放/转格式 + 重新打包
├─ .github/workflows/build-ipa.yml      GitHub Actions：自动构建未签名 IPA
└─ README.md
```

## App 里的操作流程（无自动监控）

1. 画图软件里把整套图导出到一个文件夹（中文角色名或包内原名都认：`26键面板.png`、`26键按压面板.png`、`预览图.png`、`按键音.aiff` …）
2. 打开 App，选择 **底包**（.bds / .zip）
3. 选择 **素材文件夹**（整个文件夹会复制进 App 沙盒）
4. 需要的话填 **主题名**、选择应用到 `全部主题 / dark / light`、开关缩放 / 同步组 / 写入主题名
5. 点 **生成并导出 ZIP**，等一两秒…十几秒（图片多时慢一点），弹出系统存盘面板，指定导出路径即可；同时会留一份在 App 的「文件 → 我的 iPhone → 皮肤换装」里，并可点「分享 / 存储上次生成的 ZIP」再次导出。

## 在 Mac 上编译 / 自己签名出 IPA

1. 用 Xcode 15 或更高版本打开 `SkinPatch.xcodeproj`
2. 选中 `SkinPatch` Target → Signing & Capabilities → 选自己的 Team（或 Automatic Signing，改 Bundle Identifier）
3. 连真机 Run 调试；或菜单 **Product → Archive → Distribute App → Development / Ad Hoc → Export** 得到已签名的 IPA

部署目标 iOS 15.0，目前只支持 iPhone（`TARGETED_DEVICE_FAMILY = 1`）。

## 不用自己的 Mac：GitHub 云编译出未签名 IPA

GitHub Actions 提供云端 macOS 机器（macos-14，自带 Xcode），构建完全在 GitHub 上跑，本地不需要 Mac。

### 方式 A：网页上传（不用装 git）

1. GitHub 右上角 **+ → New repository**，建一个仓库（Private 也行，名字如 `skinpatch-ios`）
2. 在新仓库页点 **Add file → Upload files**，把本目录里的 `SkinPatch` 文件夹、`SkinPatch.xcodeproj` 文件夹、`README.md` 拖进去，Commit。
   - 网页上传时 `.github` 隐藏文件夹可能拖不进去，所以下一步单独建工作流文件
3. 仓库页 **Add file → Create new file**，文件名填：
   `.github/workflows/build-ipa.yml`
   （输入斜杠会自动建目录），内容把本目录 `.github/workflows/build-ipa.yml` 整个复制进去，Commit。
4. 打开仓库的 **Actions** 标签页 → 左侧 `build-unsigned-ipa` → 最近一次运行（push 会自动触发；也可以点 **Run workflow** 手动触发）
5. 等约 3~5 分钟变绿，点进这次运行 → 页面下方 **Artifacts** → 下载 `SkinPatch-unsigned-ipa`（解压出 `SkinPatch-unsigned.ipa`）
6. 用你自己的签名工具 / 证书重签安装

### 方式 B：有 git 命令行

```bash
cd skin_patch_ios          # 本目录，作为仓库根（.github 必须在根目录）
git init && git add -A && git commit -m "skinpatch ios"
git branch -M main
git remote add origin https://github.com/<你的用户名>/skinpatch-ios.git
git push -u origin main
```

推送后同上到 Actions 下载 artifact。

工作流做的事情：`xcodebuild -project SkinPatch.xcodeproj -scheme SkinPatch -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build`，再把 `SkinPatch.app` 装进 `Payload/` 压成 `.ipa`，并清掉 `_CodeSignature`。未签名 IPA 需要用你的证书重签后再安装。

## 说明 / 限制

- 当前制作环境是 Windows，没有 Xcode，**未在本机实际编译过 iOS 工程**；需要按上面任一方式在 macOS 上构建。
- JS 引擎的识别/映射/替换/重新打包逻辑已用 Node + JSZip 跑通并与桌面版结果对照；canvas 缩放路径依赖浏览器 API，桌面 Node 里没测到像素级结果。
- 图片：尺寸不一致且开启「按底包尺寸缩放」时用 canvas 高质量缩放；格式不同（jpg/webp→png 等）自动转码。
- 音频（aiff/ogg）、demo.png（根 + dark + light）、Info.txt 的 Name 写入逻辑与桌面版一致。
- 素材文件夹里可以放 `映射.txt`（格式 `导出名 => 目标`），会覆盖内置映射。
