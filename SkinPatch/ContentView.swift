import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// 给 fileExporter 用的内存文件。
struct ZipDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip, .data] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 真正的文件夹选择器：直接包 UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)。
/// 不用 SwiftUI 的 .fileImporter（在部分 iOS 版本上文件夹模式点“打开”会返回上一级、不回调）。
struct FolderPicker: UIViewControllerRepresentable {
    var onPick: ([URL]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onPick([])
        }
    }
}

/// 备选：直接多选素材文件（点“打开”后把选中的文件都当素材处理）。
struct FilesPicker: UIViewControllerRepresentable {
    var onPick: ([URL]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: false)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = true
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onPick([])
        }
    }
}

struct AssetItem {
    let rel: String
    let url: URL
}

/// 能被识别的文件名（包内原名 + 中文角色名 + 映射目标），小写。由 base.bds 和默认映射生成。
private let themeKitKnownNames: Set<String> = [
    "123.png",
    "123.til",
    "123a.png",
    "123a.til",
    "123键盘按压面板.png",
    "123键盘面板.png",
    "26.png",
    "26.til",
    "26a.png",
    "26a.til",
    "26y.png",
    "26y.til",
    "26ya.png",
    "26ya.til",
    "26键按压面板.png",
    "26键按键音.aiff",
    "26键按键音.ogg",
    "26键英文按压面板.png",
    "26键英文面板.png",
    "26键面板.png",
    "9.png",
    "9.til",
    "9a.png",
    "9a.til",
    "9键按压面板.png",
    "9键面板.png",
    "abj.png",
    "abj.til",
    "aguangbo.png",
    "aguangbo.til",
    "aj.aiff",
    "aj.ogg",
    "ajgn.aiff",
    "ajgn.ogg",
    "ajhc.aiff",
    "ajhc.ogg",
    "anim.ini",
    "atb.png",
    "atb.til",
    "axmb.png",
    "axmb.til",
    "axtb.png",
    "axtb.til",
    "bh.ini",
    "bh.png",
    "bh.til",
    "bha.png",
    "bha.til",
    "cand1.cnd",
    "com.baidu.inputmethod.toolbarmenuitems.nijigen.plist",
    "com.baidu.inputmethod.toolbarmenuitems.plist",
    "customimageconfig.plist",
    "def_26.ini",
    "def_9.ini",
    "default.css",
    "demo.png",
    "dltb.png",
    "dltb.til",
    "en_26.ini",
    "en_26h.ini",
    "en_26s.ini",
    "en_26sh.ini",
    "en_9.ini",
    "en_9s.ini",
    "event.ini",
    "gen.ini",
    "gnqj.png",
    "gnqj.til",
    "guangbo.png",
    "hiht.png",
    "hiht.til",
    "hint1.pop",
    "hw_full.ini",
    "hw_grid.ini",
    "info.txt",
    "logo.ini",
    "ly1_iphone@3x.png",
    "ly2_iphone@3x.png",
    "ly3_iphone@3x.png",
    "ly4_iphone@3x.png",
    "ly5_iphone@3x.png",
    "num_9.ini",
    "num_9h.ini",
    "pop_input_icons.png",
    "pop_input_icons.til",
    "pop_menu_icons.png",
    "pop_menu_icons.til",
    "py_26.ini",
    "py_9.ini",
    "py_9.ini.bak",
    "qj.png",
    "qj.til",
    "sel_ch.ini",
    "shouxie.png",
    "shouxie.til",
    "switchconfig.json",
    "symbol.ini",
    "symbol.ini.bak",
    "tb.png",
    "tb.til",
    "voice.ini",
    "九宫格按压面板.png",
    "九宫格面板.png",
    "光波.png",
    "删除空格键.aiff",
    "删除空格键.ogg",
    "删除键音效.aiff",
    "删除键音效.ogg",
    "回车键.aiff",
    "回车键.ogg",
    "回车音效.aiff",
    "回车音效.ogg",
    "手写.png",
    "手写面板.png",
    "按压光波.png",
    "按压图标.png",
    "按压弹出图标.png",
    "按压漂浮物.png",
    "按键音.aiff",
    "按键音.ogg",
    "数字键盘按压面板.png",
    "数字键盘面板.png",
    "文字.png",
    "漂浮物.png",
    "笔画按压面板.png",
    "笔画面板.png",
    "符号面板.png",
    "苹果按键音.aiff",
    "苹果按键音.ogg",
    "顶栏.png",
    "顶栏图标.png",
    "预览图.png"
]

private let themeKitAllowedExts: Set<String> = [
    "png", "jpg", "jpeg", "webp", "bmp", "gif",
    "aiff", "ogg", "ini", "cnd", "pop", "json", "plist", "css", "til", "txt"
]

/// 和 JS 引擎一致的“去掉重名后缀”规则：26键面板 (1).png / 26键面板副本.png -> 26键面板.png
private func cleanExportName(_ name: String) -> String {
    var stem = name
    var ext = ""
    if let dot = name.lastIndex(of: "."), dot != name.startIndex {
        stem = String(name[..<dot])
        ext = String(name[dot...])
    }
    stem = stem.trimmingCharacters(in: .whitespaces)
    if let r = stem.range(of: #"\s*[\(（]\s*\d+\s*[\)）]\s*$"#, options: .regularExpression) {
        stem.removeSubrange(r)
    }
    if let r = stem.range(of: #"\s+copy\s*$"#, options: [.regularExpression, .caseInsensitive]) {
        stem.removeSubrange(r)
    }
    if let r = stem.range(of: #"\s*副本\s*$"#, options: .regularExpression) {
        stem.removeSubrange(r)
    }
    let s = stem.trimmingCharacters(in: .whitespaces)
    return (s.isEmpty ? stem : s) + ext
}

struct ContentView: View {
    @StateObject private var patcher = PatcherController()

    @State private var scopedURL: URL? = nil
    @State private var assetItems: [AssetItem] = []
    @State private var assetsDisplay = ""
    @State private var showAssetsPicker = false
    @State private var showFilesPicker = false
    @State private var scanning = false

    @State private var themeName = ""
    @State private var fit = true
    @State private var outName = ""

    @State private var busy = false
    @State private var logText = ""
    @State private var alertMessage = ""
    @State private var showAlertFlag = false
    @State private var showHelp = false

    @State private var exportDocument: ZipDocument? = nil
    @State private var exportFileName = ""
    @State private var showExporter = false
    @State private var lastOutputURL: URL? = nil
    @State private var showShare = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("① 素材文件夹（作者把整套图导出到这里）")) {
                    Button {
                        showAssetsPicker = true
                    } label: {
                        HStack {
                            Text(assetsDisplay.isEmpty ? "选择素材文件夹" : assetsDisplay)
                            Spacer()
                            Image(systemName: "folder.badge.plus")
                        }
                    }
                    .disabled(scanning)
                    Button {
                        showFilesPicker = true
                    } label: {
                        HStack {
                            Text("备选：直接多选素材文件")
                            Spacer()
                            Image(systemName: "doc.on.doc")
                        }
                    }
                    .disabled(scanning)
                    Text("选文件夹：进到素材文件夹里，点右上角「打开」即可选中该文件夹。\n底包已内置（乐妍底包），不用再选底包；dark / light 两套自动一起更新。文件名用中文角色名或包内原名都认：26键面板.png、顶栏.png、预览图.png、按键音.aiff …")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("② 选项")) {
                    TextField("主题名（可选，写入皮肤包名称）", text: $themeName)
                    Toggle("按底包尺寸自动缩放图片", isOn: $fit)
                }

                Section(header: Text("③ 导出")) {
                    TextField("输出文件名（.zip）", text: $outName)
                    Button {
                        Task { await generate() }
                    } label: {
                        Text(busy ? "正在打包…" : "生成并导出 ZIP")
                            .bold()
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(busy || scanning || assetItems.isEmpty)

                    if lastOutputURL != nil {
                        Button {
                            showShare = true
                        } label: {
                            Text("分享 / 存储上次生成的 ZIP")
                        }
                    }
                }

                Section(header: Text("日志")) {
                    ScrollView {
                        Text(logText.isEmpty ? " " : logText)
                            .font(.footnote.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(minHeight: 140, maxHeight: 240)
                }

                Section {
                    Button {
                        showHelp = true
                    } label: {
                        HStack {
                            Text("使用说明 / 文件名对照表")
                            Spacer()
                            Image(systemName: "questionmark.circle")
                        }
                    }
                }
            }
            .background(
                // 隐藏的网页引擎，固定在视图树里（不随列表滚动被回收）
                PatcherWebView(controller: patcher)
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                    .allowsHitTesting(false)
            )
            .navigationTitle("ThemeKit键盘工具")
            .sheet(isPresented: $showAssetsPicker) {
                FolderPicker { urls in
                    showAssetsPicker = false
                    if let url = urls.first {
                        handlePickedFolder(url)
                    }
                }
            }
            .sheet(isPresented: $showFilesPicker) {
                FilesPicker { urls in
                    showFilesPicker = false
                    if !urls.isEmpty {
                        Task { await handlePickedFiles(urls) }
                    }
                }
            }
            .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .zip, defaultFilename: exportFileName) { result in
                switch result {
                case .success(let url):
                    logText += "\n已导出到：" + url.lastPathComponent
                case .failure(let error):
                    logText += "\n已留在 App 的「文件 → 我的 iPhone → ThemeKit键盘工具」里（导出面板：" + error.localizedDescription + "）"
                }
            }
            .sheet(isPresented: $showShare) {
                if let url = lastOutputURL {
                    ShareSheet(items: [url])
                }
            }
            .sheet(isPresented: $showHelp) {
                HelpView()
            }
            .alert("提示", isPresented: $showAlertFlag) {
                Button("好", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    // MARK: - 选择素材文件夹 / 素材文件
    /// 只拿安全作用域 URL，不整目录拷贝（目录可能是 GB 级的备份文件夹）。
    private func handlePickedFolder(_ url: URL) {
        // 立刻给反馈，避免用户以为按钮没反应
        assetsDisplay = url.lastPathComponent + "（正在读取…）"
        logText = "已选择文件夹：\(url.lastPathComponent)\n正在扫描里面的素材文件…"
        scanning = true

        let scoped = url.startAccessingSecurityScopedResource()
        if let old = scopedURL { old.stopAccessingSecurityScopedResource() }
        scopedURL = url
        _ = scoped
        assetItems = []

        Task { await scanFolder(url) }
    }

    /// 备选：用户直接多选了若干文件。
    @MainActor
    private func handlePickedFiles(_ urls: [URL]) async {
        assetsDisplay = "\(urls.count) 个文件（正在读取…）"
        logText = "已选择 \(urls.count) 个文件，正在筛选素材…"
        scanning = true
        if let old = scopedURL { old.stopAccessingSecurityScopedResource() }
        scopedURL = nil
        assetItems = []

        let known = themeKitKnownNames
        let out = await Task.detached(priority: .userInitiated) { () -> (items: [AssetItem], skipped: Int) in
            var items: [AssetItem] = []
            var skipped = 0
            for u in urls {
                let _ = u.startAccessingSecurityScopedResource()
                let name = u.lastPathComponent
                let lower = name.lowercased()
                let ext = u.pathExtension.lowercased()
                if lower == "映射.txt" {
                    items.append(AssetItem(rel: name, url: u))
                    continue
                }
                guard themeKitAllowedExts.contains(ext) else { skipped += 1; continue }
                let cleaned = cleanExportName(name).lowercased()
                guard known.contains(cleaned) else { skipped += 1; continue }
                items.append(AssetItem(rel: name, url: u))
            }
            return (items, skipped)
        }.value

        assetItems = out.items
        scanning = false
        if out.items.isEmpty {
            assetsDisplay = "0 个可用文件"
            logText = "所选文件里没有能识别的皮肤素材（跳过 \(out.skipped) 个）。\n请选 26键面板.png、顶栏.png 这类中文名或 26.png、abj.png 这类包内原名。"
        } else {
            assetsDisplay = "\(out.items.count) 个素材文件（跳过 \(out.skipped) 个）"
            logText = "已选素材文件：\(out.items.count) 个（跳过 \(out.skipped) 个无关文件）"
        }
    }

    /// 后台遍历文件夹，只挑能识别的皮肤素材文件（不读取内容、不复制）。
    @MainActor
    private func scanFolder(_ url: URL) async {
        let known = themeKitKnownNames
        let out = await Task.detached(priority: .userInitiated) { () -> (items: [AssetItem], skipped: Int) in
            let fm = FileManager.default
            var knownSet = known

            // 文件夹里如果有 映射.txt，把里面的“导出名”也加入可识别名单
            let mapURL = url.appendingPathComponent("映射.txt")
            if let data = try? Data(contentsOf: mapURL) {
                let text = String(data: data, encoding: .utf8) ?? ""
                for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
                    let s = String(line).trimmingCharacters(in: .whitespaces)
                    if s.isEmpty || s.hasPrefix("#") { continue }
                    let left: String
                    if let r = s.range(of: "=>") { left = String(s[..<r.lowerBound]) }
                    else if let r = s.range(of: "=") { left = String(s[..<r.lowerBound]) }
                    else { continue }
                    let src = left.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\", with: "/")
                    if let last = src.split(separator: "/").last {
                        knownSet.insert(cleanExportName(String(last)).lowercased())
                    }
                }
            }

            var items: [AssetItem] = []
            var skipped = 0
            let basePath = url.standardizedFileURL.resolvingSymlinksInPath().path
            if let en = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles]) {
                for case let f as URL in en {
                    let vals = try? f.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                    guard vals?.isRegularFile == true else { continue }
                    let full = f.standardizedFileURL.resolvingSymlinksInPath().path
                    guard full.hasPrefix(basePath + "/") else { skipped += 1; continue }
                    let rel = String(full.dropFirst(basePath.count + 1))
                    let name = f.lastPathComponent
                    let lower = name.lowercased()
                    if lower == "映射.txt" {
                        items.append(AssetItem(rel: rel, url: f))
                        continue
                    }
                    let ext = f.pathExtension.lowercased()
                    if !themeKitAllowedExts.contains(ext) { skipped += 1; continue }
                    let cleaned = cleanExportName(name).lowercased()
                    let relLower = rel.lowercased()
                    let isThemePath = relLower.hasPrefix("dark/") || relLower.hasPrefix("light/") || relLower.hasPrefix("skin/")
                    guard knownSet.contains(cleaned) || isThemePath else { skipped += 1; continue }
                    let size = Int64(vals?.fileSize ?? 0)
                    guard size <= 60 * 1024 * 1024 else { skipped += 1; continue }
                    items.append(AssetItem(rel: rel, url: f))
                }
            }
            return (items, skipped)
        }.value

        assetItems = out.items
        scanning = false
        if out.items.isEmpty {
            assetsDisplay = url.lastPathComponent + "（0 个可用文件）"
            logText = "已选择文件夹：\(url.lastPathComponent)\n但里面没找到能识别的皮肤素材文件（跳过 \(out.skipped) 个无关文件）。\n请确认文件夹里是导出好的图，如 26键面板.png、顶栏.png，或包内原名 26.png、abj.png。"
        } else {
            assetsDisplay = url.lastPathComponent + "（\(out.items.count) 个素材）"
            logText = "已选素材文件夹：\(url.lastPathComponent)（找到 \(out.items.count) 个素材，跳过 \(out.skipped) 个无关文件）"
        }
    }

    // MARK: - 生成并导出 ZIP
    @MainActor
    private func generate() async {
        if busy { return }
        guard !assetItems.isEmpty else {
            fail("请先选择包含素材的文件夹")
            return
        }
        busy = true
        defer { busy = false }
        logText = "正在读取素材文件…"
        do {
            let fm = FileManager.default
            guard let webDir = Bundle.main.url(forResource: "Web", withExtension: nil) else {
                throw NSError(domain: "ThemeKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "内置资源缺失（Web 目录）"])
            }
            let baseData = try Data(contentsOf: webDir.appendingPathComponent("base.bds"))

            let items = assetItems
            let payload = await Task.detached(priority: .userInitiated) { () -> (assets: [[String: String]], failed: [String]) in
                var assets: [[String: String]] = []
                var failed: [String] = []
                for it in items {
                    do {
                        let d = try Data(contentsOf: it.url)
                        assets.append(["rel": it.rel, "b64": d.base64EncodedString()])
                    } catch {
                        failed.append(it.rel)
                    }
                }
                return (assets, failed)
            }.value

            if payload.assets.isEmpty {
                throw NSError(domain: "ThemeKit", code: 2, userInfo: [NSLocalizedDescriptionKey: "所有素材文件都读取失败（可能文件在 iCloud 里没下载，或文件夹权限已失效）"])
            }

            let options: [String: Any] = [
                "scope": "all",
                "fit": fit,
                "sync": false,
                "name": themeName.trimmingCharacters(in: .whitespacesAndNewlines),
                "writeInfo": true
            ]

            logText = "正在替换并打包（图片多时稍等几秒）…"
            let out = try await patcher.run(baseName: "内置底包", baseData: baseData, assets: payload.assets, options: options)
            logText = out.log + (payload.failed.isEmpty ? "" : "\n[提示] \(payload.failed.count) 个文件读取失败已跳过：" + payload.failed.prefix(3).joined(separator: "、"))

            var fileName = outName.trimmingCharacters(in: .whitespacesAndNewlines)
            if fileName.isEmpty {
                let base = themeName.trimmingCharacters(in: .whitespacesAndNewlines)
                fileName = (base.isEmpty ? "ThemeKit主题" : base) + ".zip"
            }
            if !fileName.lowercased().hasSuffix(".zip") && !fileName.lowercased().hasSuffix(".bds") {
                fileName += ".zip"
            }
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let saved = docs.appendingPathComponent(fileName)
            try out.data.write(to: saved, options: .atomic)
            lastOutputURL = saved

            var exportDefault = fileName
            if exportDefault.lowercased().hasSuffix(".zip") {
                exportDefault = String(exportDefault.dropLast(4))
            }
            exportFileName = exportDefault
            exportDocument = ZipDocument(data: out.data)
            showExporter = true
        } catch {
            logText = "出错：" + error.localizedDescription
            fail("打包失败：" + error.localizedDescription)
        }
    }

    private func fail(_ message: String) {
        alertMessage = message
        showAlertFlag = true
    }

    private func fail(_ error: Error) {
        fail(error.localizedDescription)
    }
}

// MARK: - 内置使用说明
struct HelpView: View {
    @Environment(\.presentationMode) var presentationMode

    private let text = """
ThemeKit键盘工具 · 使用说明

【怎么用】
1. 作者把整套图（画图软件里导出的全部文件）放进同一个文件夹。
   文件名用中文角色名或包内原名都可以，例如 26键面板.png、顶栏.png、预览图.png、按键音.aiff。
   画图软件自动加的后缀（如“26键面板 (1).png”“26键面板副本.png”）会自动去掉。
2. 打开 ThemeKit，点「选择素材文件夹」，选这个文件夹。
   （文件夹里其它无关文件会自动跳过，比如整个微信备份文件夹也可以选，只挑能识别的素材。）
3. 主题名（可选）：填了会写进皮肤包的 Info.txt（显示在输入法里的名字）；不填就不改。
4. 点「生成并导出 ZIP」，在系统保存面板里选存放位置（如“存储到文件”）。
   打包完成后也会留一份在“文件 → 我的 iPhone → ThemeKit键盘工具”。
5. 得到的 ZIP 就是替换好的皮肤包。若百度输入法要 .bds，把后缀改回 .bds 即可。

【内置底包】
底包已内置（乐妍底包），不用再选底包。
包里的 dark / light 两套会同时更新（皮肤包里本来就各有一份），
所以旧版本里的“全部主题 / dark / light”三个选项已移除——那是选只改深色子包还是只改浅色子包的意思。

【图片处理】
· 新图尺寸和底包不一样：自动按底包原尺寸缩放（切片坐标依赖原尺寸）。
· 导出成 jpg / webp 也可以：自动转成目标 png。
· 导出后只按文件名替换对应的那一张图：26键面板.png → 26.png，26键按压面板.png → 26a.png，互不影响。
· 预览图.png 会同时替换包根 demo.png 和 dark、light 里的 demo.png。

【中文文件名对照表】
26键面板.png → 26.png        26键按压面板.png → 26a.png
26键英文面板.png → 26y.png    26键英文按压面板.png → 26ya.png
9键面板.png → 9.png          9键按压面板.png → 9a.png
123键盘面板.png → 123.png    123键盘按压面板.png → 123a.png
符号面板.png → axmb.png       手写.png → shouxie.png
笔画面板.png → bh.png         笔画按压面板.png → bha.png
顶栏.png → abj.png            顶栏图标.png → dltb.png
文字.png → qj.png
按压图标.png → atb.png        漂浮物.png → axtb.png
光波.png → aguangbo.png
预览图.png → demo.png（包根 + dark + light）
苹果按键音.aiff → aj.aiff
删除空格键.aiff → ajgn.aiff
回车键.aiff → ajhc.aiff
按键音.ogg → aj.ogg
删除空格键.ogg → ajgn.ogg
回车键.ogg → ajhc.ogg
（苹果底包里的 ogg 音效也要一起替换）

【其他】
· logo 目录里的图按原名替换：ly1_iphone@3x.png…ly5_iphone@3x.png、pop_input_icons.png、pop_menu_icons.png 等。
· 素材文件夹里可以放 映射.txt，每行“导出名 => 目标名”（可写多个目标，用逗号分隔），
  用来处理名字对不上的文件，例如：我的背景.png => gnqj.png
· 底包不会改动；每次生成的输出都是新的 ZIP。
"""

    var body: some View {
        NavigationView {
            ScrollView {
                Text(text)
                    .font(.footnote)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("使用说明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
    }
}
