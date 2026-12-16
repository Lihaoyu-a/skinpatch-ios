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
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.permittedArrowDirections = []
        }
        return vc
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 用 UIKit 以「模态」方式直接弹出系统文件选择器，并把关键回调日志回传给界面。
/// - 选文件夹：必须用 `forOpeningContentTypes: [.folder]`（系统限制，仅支持原地访问）
/// - 多选文件 / ZIP：使用 `asCopy: true`，系统直接把选中文件拷贝到 App 沙盒，绕开自签/重签环境下原地安全作用域授权失败的问题
final class DocumentPickerPresenter: NSObject, ObservableObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    enum Kind { case folder, files }
    var onPick: (([URL]) -> Void)?
    var onLog: ((String) -> Void)?
    private var didFinish = false

    func presentPicker(_ kind: Kind) {
        DispatchQueue.main.async {
            self.didFinish = false
            let kindLabel = (kind == .folder) ? "文件夹" : "文件/ZIP(asCopy)"
            let bundleId = Bundle.main.bundleIdentifier ?? "?"
            let iosVer = UIDevice.current.systemVersion
            guard let top = Self.topViewController() else {
                self.emitLog("[调试] 打开选择器(\(kindLabel))失败：未找到顶层 ViewController | iOS \(iosVer) | \(bundleId)")
                self.finish([])
                return
            }
            self.emitLog("[调试] 准备弹出选择器(\(kindLabel)) | iOS \(iosVer) | \(bundleId) | top=\(type(of: top))")

            let picker: UIDocumentPickerViewController
            switch kind {
            case .folder:
                picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
                picker.allowsMultipleSelection = false
            case .files:
                picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
                picker.allowsMultipleSelection = true
            }
            picker.shouldShowFileExtensions = true
            picker.delegate = self
            picker.presentationController?.delegate = self
            top.present(picker, animated: true) { [weak self] in
                self?.emitLog("[调试] 系统选择器界面已弹出(\(kindLabel))")
            }
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let windows = activeScene?.windows ?? scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first(where: { !$0.isHidden }) ?? windows.first
        var top = window?.rootViewController
        while let p = top?.presentedViewController, !p.isBeingDismissed {
            top = p
        }
        return top
    }

    private func emitLog(_ msg: String) {
        let logCb = onLog
        DispatchQueue.main.async { logCb?(msg) }
    }

    private func finish(_ urls: [URL]) {
        guard !didFinish else { return }
        didFinish = true
        let cb = onPick
        DispatchQueue.main.async { cb?(urls) }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        emitLog("[调试] didPickDocumentsAt 回调触发：\(urls.count) 项，首项=\(urls.first?.lastPathComponent ?? "无")")
        if !controller.isBeingDismissed, controller.presentingViewController != nil {
            controller.dismiss(animated: true)
        }
        finish(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        emitLog("[调试] documentPickerWasCancelled 回调触发")
        finish([])
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        emitLog("[调试] 选择器被下拉关闭（presentationControllerDidDismiss）")
        finish([])
    }
}

struct AssetItem {
    let rel: String
    let url: URL
    var isZip: Bool = false
    var themeHint: String = ""
}

struct AppFolderEntry: Identifiable {
    let id = UUID()
    let title: String
    let url: URL
    let isZip: Bool
    let isDirectory: Bool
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

private let themeKitImageExts: Set<String> = [
    "png", "jpg", "jpeg", "webp", "bmp", "gif"
]

private let themeKitAllowedExts: Set<String> = [
    "png", "jpg", "jpeg", "webp", "bmp", "gif",
    "aiff", "ogg", "ini", "cnd", "pop", "json", "plist", "css", "til", "txt"
]

private let appInboxFolderName = "放入素材"
private let appExportFolderName = "导出成品"
private let appPlaceholderFileName = "把素材放这里.txt"

/// 和 JS 引擎一致的“去掉重名后缀 + 双扩展名”规则：
/// 26键面板 (1).png / 26键面板副本.png -> 26键面板.png；26.png.PNG -> 26.PNG
private func cleanExportName(_ name: String) -> String {
    var stem = name
    var ext = ""
    if let dot = name.lastIndex(of: "."), dot != name.startIndex {
        stem = String(name[..<dot])
        ext = String(name[dot...])
    }
    let extNoDot = ext.hasPrefix(".") ? String(ext.dropFirst()).lowercased() : ext.lowercased()
    stem = stem.trimmingCharacters(in: .whitespaces)
    for _ in 0..<4 {
        let prev = stem
        if let r = stem.range(of: #"\s*[\(（]\s*\d+\s*[\)）]\s*$"#, options: .regularExpression) {
            stem.removeSubrange(r)
        }
        if let r = stem.range(of: #"\s+copy\s*$"#, options: [.regularExpression, .caseInsensitive]) {
            stem.removeSubrange(r)
        }
        if let r = stem.range(of: #"\s*副本\s*$"#, options: .regularExpression) {
            stem.removeSubrange(r)
        }
        stem = stem.trimmingCharacters(in: .whitespaces)
        if themeKitAllowedExts.contains(extNoDot),
           let dot2 = stem.lastIndex(of: "."), dot2 != stem.startIndex {
            let subExt = String(stem[stem.index(after: dot2)...]).lowercased()
            if themeKitAllowedExts.contains(subExt) {
                stem = String(stem[..<dot2]).trimmingCharacters(in: .whitespaces)
            }
        }
        if stem == prev { break }
    }
    let s = stem.trimmingCharacters(in: .whitespaces)
    return (s.isEmpty ? stem : s) + ext
}

/// 判断文件名是否命中白名单（支持 jpg/webp/jpeg 等图片自动按 .png 名称匹配）。
private func isRecognizedAssetName(_ name: String, known: Set<String>) -> Bool {
    let lower = name.lowercased()
    if lower == "映射.txt" { return true }
    let ext = (name as NSString).pathExtension.lowercased()
    guard themeKitAllowedExts.contains(ext) else { return false }
    let cleaned = cleanExportName(name).lowercased()
    if known.contains(cleaned) { return true }
    if themeKitImageExts.contains(ext), let dot = cleaned.lastIndex(of: ".") {
        let stem = String(cleaned[..<dot])
        if known.contains(stem + ".png") { return true }
    }
    return false
}

/// 用 NSFileCoordinator 兜底读取单个文件，兼容 FileProvider / iCloud / 本地目录。
private func readDataCoordinated(from url: URL) throws -> Data {
    do {
        return try Data(contentsOf: url)
    } catch let directErr {
        var coordErr: NSError?
        var readResult: Result<Data, Error>?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordErr) { coordinatedURL in
            readResult = Result { try Data(contentsOf: coordinatedURL) }
        }
        if let r = readResult {
            return try r.get()
        }
        if let ce = coordErr {
            throw ce
        }
        throw directErr
    }
}

/// 枚举本地或已授权目录中的素材文件（不拷贝整个目录）。
private func enumerateFolderAssets(_ url: URL, known: Set<String>, maxDepth: Int? = nil) -> (items: [AssetItem], skipped: Int) {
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
    var basePath = url.standardizedFileURL.resolvingSymlinksInPath().path
    while basePath.count > 1 && basePath.hasSuffix("/") {
        basePath.removeLast()
    }
    let options: FileManager.DirectoryEnumerationOptions = (maxDepth == 1)
        ? [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        : [.skipsHiddenFiles]

    if let en = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: options) {
        for case let f as URL in en {
            let vals = try? f.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard vals?.isRegularFile == true else { continue }
            let full = f.standardizedFileURL.resolvingSymlinksInPath().path
            guard full.hasPrefix(basePath + "/") else { skipped += 1; continue }
            let rel = String(full.dropFirst(basePath.count + 1))
            let name = f.lastPathComponent
            if name == appPlaceholderFileName { continue }
            let lower = name.lowercased()
            if lower == "映射.txt" {
                items.append(AssetItem(rel: rel, url: f))
                continue
            }
            let ext = f.pathExtension.lowercased()
            if !themeKitAllowedExts.contains(ext) { skipped += 1; continue }
            let relLower = rel.lowercased()
            let themePrefixes = ["dark/", "light/", "skin/", "暗黑/", "暗黑模式/", "深色/", "深色模式/", "夜间/", "夜间模式/", "黑夜/", "日间/", "日间模式/", "浅色/", "浅色模式/", "白天/", "亮色/"]
            let isThemePath = themePrefixes.contains(where: { relLower.hasPrefix($0) })
            guard isRecognizedAssetName(name, known: knownSet) || isThemePath else { skipped += 1; continue }
            let size = Int64(vals?.fileSize ?? 0)
            guard size <= 60 * 1024 * 1024 else { skipped += 1; continue }
            items.append(AssetItem(rel: rel, url: f))
        }
    }
    return (items, skipped)
}

/// 创建按槽位隔离的沙盒临时目录，用于保存拷贝导入的文件/ZIP（主素材与暗黑素材互不覆盖）。
private func makePickedTempDir(slot: String) -> URL {
    let fm = FileManager.default
    let slotRoot = fm.temporaryDirectory
        .appendingPathComponent("ThemeKitPicked", isDirectory: true)
        .appendingPathComponent(slot, isDirectory: true)
    try? fm.removeItem(at: slotRoot)
    let dir = slotRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

struct ContentView: View {
    @StateObject private var patcher = PatcherController()
    @StateObject private var picker = DocumentPickerPresenter()
    @StateObject private var auth = T3AuthManager()

    @State private var scopedURL: URL? = nil
    @State private var assetItems: [AssetItem] = []
    @State private var assetsDisplay = ""
    @State private var darkAssetItems: [AssetItem] = []
    @State private var darkAssetsDisplay = ""
    @State private var scanning = false

    @State private var appFolderCandidates: [AppFolderEntry] = []
    @State private var showAppFolderPicker = false
    @State private var appFolderPickingForDark = false

    @State private var themeName = ""
    @State private var fit = true
    @State private var outName = ""

    @State private var busy = false
    @State private var logText = ""
    @State private var alertMessage = ""
    @State private var showAlertFlag = false
    @State private var showHelp = false

    @State private var lastOutputURL: URL? = nil
    @State private var showShare = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("① 主素材（日间 / 通用）")) {
                    // 方式 1：多选素材文件 / 选素材 ZIP（asCopy: true，直接拷入沙盒）
                    Button {
                        logText = ""
                        picker.onLog = nil
                        picker.onPick = { urls in
                            if !urls.isEmpty {
                                Task { await handlePickedFiles(urls, forDark: false) }
                            } else {
                                appendLog("已取消选择文件")
                            }
                        }
                        picker.presentPicker(.files)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(assetsDisplay.isEmpty ? "选择素材文件或素材 ZIP（推荐）" : assetsDisplay)
                                Text("可一次多选图片/音效，或在「文件」里把素材文件夹压缩成 .zip 后选它")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "doc.on.doc")
                        }
                    }
                    .disabled(scanning)

                    // 方式 2：直接读 App 自己的 Documents 文件夹（整文件夹免压缩）
                    Button {
                        scanAppDocumentsFolder(forDark: false)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("从 App 文件夹读取整套素材")
                                Text("把素材文件夹或 ZIP 放到「文件 → 我的 iPhone → ThemeKit键盘工具 → 放入素材」")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "tray.and.arrow.down")
                        }
                    }
                    .disabled(scanning)

                    Text("不单独选暗黑素材时，主素材会自动同步到日间 + 暗黑两套；如果素材包/文件夹里本身分了「日间/」「暗黑/」（或 light/、dark/）子目录，也会自动分别对应。\n支持中文名、原名、双后缀（如 26.png.PNG）以及 jpg/webp 自动转 png。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("② 暗黑模式单独素材（可选）")) {
                    Button {
                        picker.onLog = nil
                        picker.onPick = { urls in
                            if !urls.isEmpty {
                                Task { await handlePickedFiles(urls, forDark: true) }
                            } else {
                                appendLog("已取消选择暗黑模式素材")
                            }
                        }
                        picker.presentPicker(.files)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(darkAssetsDisplay.isEmpty ? "选择暗黑模式文件或 ZIP（可选）" : darkAssetsDisplay)
                                Text("若暗黑模式用了不同面板图或字体颜色（default.css），在这里单独选")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "moon.stars")
                        }
                    }
                    .disabled(scanning)

                    Button {
                        scanAppDocumentsFolder(forDark: true)
                    } label: {
                        HStack {
                            Text("从 App 文件夹读取暗黑素材")
                            Spacer()
                            Image(systemName: "tray.and.arrow.down")
                        }
                    }
                    .disabled(scanning)

                    if !darkAssetItems.isEmpty {
                        Button(role: .destructive) {
                            darkAssetItems = []
                            darkAssetsDisplay = ""
                            appendLog("已清除单独的暗黑模式素材（将恢复日间+暗黑同步）")
                        } label: {
                            Text("清除暗黑模式素材")
                        }
                    }
                }

                Section(header: Text("③ 选项")) {
                    TextField("主题名（可选，写入皮肤包名称）", text: $themeName)
                    Toggle("按底包尺寸自动缩放图片", isOn: $fit)
                }

                Section(header: Text("④ 导出")) {
                    TextField("输出文件名（默认 .bdi）", text: $outName)
                    Button {
                        Task { await generate() }
                    } label: {
                        Text(busy ? "正在打包…" : "生成并导出皮肤包（.bdi）")
                            .bold()
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!auth.isAuthorized || busy || scanning || (assetItems.isEmpty && darkAssetItems.isEmpty))

                    if lastOutputURL != nil {
                        Button {
                            showShare = true
                        } label: {
                            HStack {
                                Text("分享 / 存储上次生成的皮肤包")
                                Spacer()
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                    }
                }

                Section(header: Text("日志")) {
                    ScrollView {
                        Text(logText.isEmpty ? "等待选择素材…" : logText)
                            .font(.footnote.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(minHeight: 150, maxHeight: 260)
                }

                Section {
                    HStack {
                        Image(systemName: auth.isAuthorized ? "checkmark.seal.fill" : "lock.shield")
                            .foregroundColor(auth.isAuthorized ? .green : .orange)
                        Text(auth.statusNote)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(auth.isAuthorized ? "更换卡密" : "验证") {
                            auth.logoutAndReverify()
                        }
                        .font(.footnote)
                    }
                    Button {
                        showHelp = true
                    } label: {
                        HStack {
                            Text("使用说明 / 文件名对照表")
                            Spacer()
                            Image(systemName: "questionmark.circle")
                        }
                    }
                    .sheet(isPresented: $showHelp) {
                        HelpView()
                    }
                }
            }
            .disabled(!auth.isAuthorized)
            .background(
                // 隐藏的网页引擎，固定在视图树里（不随列表滚动被回收）
                PatcherWebView(controller: patcher)
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                    .allowsHitTesting(false)
            )
            .navigationTitle("ThemeKit键盘工具")
            .onAppear {
                prepareAppFolders()
                auth.startIfNeeded()
            }
            .onOpenURL { url in
                Task { await handleIncomingURL(url) }
            }
            .confirmationDialog(appFolderPickingForDark ? "选择暗黑模式素材来源" : "选择要读取的素材来源", isPresented: $showAppFolderPicker, titleVisibility: .visible) {
                ForEach(appFolderCandidates) { entry in
                    Button(entry.title) {
                        Task { await loadAppFolderEntry(entry, forDark: appFolderPickingForDark) }
                    }
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $showShare) {
                if let url = lastOutputURL {
                    ShareSheet(items: [url])
                }
            }
            .alert("提示", isPresented: $showAlertFlag) {
                Button("好", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - 日志辅助
    @MainActor
    private func appendLog(_ line: String) {
        if logText.isEmpty {
            logText = line
        } else {
            logText += "\n" + line
        }
    }

    // MARK: - 初始化 App 可见目录（我的 iPhone → ThemeKit键盘工具）
    private func prepareAppFolders() {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let inbox = docs.appendingPathComponent(appInboxFolderName, isDirectory: true)
        let exports = docs.appendingPathComponent(appExportFolderName, isDirectory: true)
        try? fm.createDirectory(at: inbox, withIntermediateDirectories: true)
        try? fm.createDirectory(at: exports, withIntermediateDirectories: true)

        // 放一个极小的说明文件，确保 iOS「文件 → 我的 iPhone → ThemeKit键盘工具」立刻显示
        let hintFile = inbox.appendingPathComponent(appPlaceholderFileName)
        if !fm.fileExists(atPath: hintFile.path) {
            let hint = "请把画师导出的素材文件夹、图片/音效文件，或素材 .zip 压缩包放到这个文件夹里，然后回到 ThemeKit 点「从 App 文件夹读取素材」。\n"
            try? hint.write(to: hintFile, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - 方式 2：扫描 App 自己的 Documents 目录（完全免系统选择器）
    @MainActor
    private func scanAppDocumentsFolder(forDark: Bool = false) {
        appFolderPickingForDark = forDark
        prepareAppFolders()
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            fail("无法访问 App 文档目录")
            return
        }
        let inbox = docs.appendingPathComponent(appInboxFolderName, isDirectory: true)
        var candidates: [AppFolderEntry] = []

        // 1. 先检查「放入素材」内的子文件夹、ZIP 和散落素材
        if let inboxChildren = try? fm.contentsOfDirectory(at: inbox, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var hasLooseInInbox = false
            for child in inboxChildren.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let name = child.lastPathComponent
                if name == appPlaceholderFileName { continue }
                let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                if isDir {
                    candidates.append(AppFolderEntry(title: "放入素材 / \(name)（文件夹）", url: child, isZip: false, isDirectory: true))
                } else if child.pathExtension.lowercased() == "zip" {
                    candidates.append(AppFolderEntry(title: "放入素材 / \(name)（ZIP 压缩包）", url: child, isZip: true, isDirectory: false))
                } else if isRecognizedAssetName(name, known: themeKitKnownNames) {
                    hasLooseInInbox = true
                }
            }
            if hasLooseInInbox {
                candidates.insert(AppFolderEntry(title: "放入素材（当前文件夹内的素材）", url: inbox, isZip: false, isDirectory: true), at: 0)
            }
        }

        // 2. 再检查 Documents 根目录里用户直接放进来的子文件夹、ZIP 或散落素材（排除「放入素材」「导出成品」）
        if let docChildren = try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var hasLooseInDocs = false
            for child in docChildren.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let name = child.lastPathComponent
                if name == appInboxFolderName || name == appExportFolderName { continue }
                let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                if isDir {
                    candidates.append(AppFolderEntry(title: "\(name)（文件夹）", url: child, isZip: false, isDirectory: true))
                } else if child.pathExtension.lowercased() == "zip" {
                    candidates.append(AppFolderEntry(title: "\(name)（ZIP 压缩包）", url: child, isZip: true, isDirectory: false))
                } else if isRecognizedAssetName(name, known: themeKitKnownNames) {
                    hasLooseInDocs = true
                }
            }
            if hasLooseInDocs {
                candidates.append(AppFolderEntry(title: "ThemeKit键盘工具 根目录散落素材", url: docs, isZip: false, isDirectory: true))
            }
        }

        if candidates.isEmpty {
            logText = "在「文件 → 我的 iPhone → ThemeKit键盘工具 → \(appInboxFolderName)」里还没有素材。\n\n操作方法：\n1. 打开系统「文件」App\n2. 找到你的素材文件夹（或图片 / ZIP），点复制或移动\n3. 粘贴到「我的 iPhone → ThemeKit键盘工具 → \(appInboxFolderName)」\n4. 回到本 App 再点「从 App 文件夹读取素材」即可。"
            fail("App 文件夹里还没有素材，请先把素材文件夹或 ZIP 放进「文件 → 我的 iPhone → ThemeKit键盘工具 → \(appInboxFolderName)」。")
            return
        }

        if candidates.count == 1, let only = candidates.first {
            Task { await loadAppFolderEntry(only, forDark: forDark) }
        } else {
            appFolderCandidates = candidates
            showAppFolderPicker = true
        }
    }

    @MainActor
    private func loadAppFolderEntry(_ entry: AppFolderEntry, forDark: Bool = false) async {
        let hint = forDark ? "dark" : ""
        let label = forDark ? "暗黑模式素材" : "主素材"
        if !forDark { releaseScopedURL() }
        scanning = true
        if forDark {
            darkAssetItems = []
            darkAssetsDisplay = entry.url.lastPathComponent + "（正在读取…）"
        } else {
            assetItems = []
            assetsDisplay = entry.url.lastPathComponent + "（正在读取…）"
        }
        appendLog("正在从 App 文件夹读取\(label)：\(entry.title)…")

        if entry.isZip {
            let sizeBytes = (try? entry.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let mb = String(format: "%.2f", Double(sizeBytes) / 1048576.0)
            let item = AssetItem(rel: entry.url.lastPathComponent, url: entry.url, isZip: true, themeHint: hint)
            if forDark {
                darkAssetItems = [item]
                darkAssetsDisplay = "暗黑：" + entry.url.lastPathComponent + "（ZIP）"
            } else {
                assetItems = [item]
                assetsDisplay = entry.url.lastPathComponent + "（ZIP 压缩包）"
            }
            appendLog("已加载\(label) ZIP：\(entry.url.lastPathComponent)（\(mb) MB）")
            scanning = false
            return
        }

        let known = themeKitKnownNames
        let targetURL = entry.url
        let isDocsRoot = (targetURL.lastPathComponent == "Documents")
        let out = await Task.detached(priority: .userInitiated) { () -> (items: [AssetItem], skipped: Int) in
            let res = enumerateFolderAssets(targetURL, known: known, maxDepth: isDocsRoot ? 1 : nil)
            let tagged = res.items.map { AssetItem(rel: $0.rel, url: $0.url, isZip: $0.isZip, themeHint: hint) }
            return (tagged, res.skipped)
        }.value

        if forDark {
            darkAssetItems = out.items
        } else {
            assetItems = out.items
        }
        scanning = false
        if out.items.isEmpty {
            if forDark {
                darkAssetsDisplay = entry.url.lastPathComponent + "（0 个可用文件）"
            } else {
                assetsDisplay = entry.url.lastPathComponent + "（0 个可用文件）"
            }
            appendLog("读取了「\(entry.title)」，但未找到可识别的皮肤素材（跳过 \(out.skipped) 个无关文件）。")
        } else {
            if forDark {
                darkAssetsDisplay = "暗黑：" + entry.url.lastPathComponent + "（\(out.items.count) 个素材）"
            } else {
                assetsDisplay = entry.url.lastPathComponent + "（\(out.items.count) 个素材）"
            }
            appendLog("已从 App 文件夹加载\(label)：\(entry.title)（找到 \(out.items.count) 个素材，跳过 \(out.skipped) 个无关文件）")
        }
    }

    // MARK: - 方式 1：多选文件 / 选素材 ZIP（asCopy: true）
    @MainActor
    private func handlePickedFiles(_ urls: [URL], forDark: Bool = false) async {
        let hint = forDark ? "dark" : ""
        let slot = forDark ? "dark" : "main"
        let label = forDark ? "暗黑模式素材" : "主素材"
        if !forDark { releaseScopedURL() }
        if forDark {
            darkAssetsDisplay = "\(urls.count) 个文件（正在读取…）"
            darkAssetItems = []
        } else {
            assetsDisplay = "\(urls.count) 个文件（正在读取…）"
            assetItems = []
        }
        appendLog("已收到 \(urls.count) 个\(label)文件，正在转存并筛选…")
        scanning = true

        let known = themeKitKnownNames
        let out = await Task.detached(priority: .userInitiated) { () -> (items: [AssetItem], skipped: Int, zipCount: Int, copyErr: Int) in
            let stagingDir = makePickedTempDir(slot: slot)
            var items: [AssetItem] = []
            var skipped = 0
            var zipCount = 0
            var copyErr = 0

            for (idx, u) in urls.enumerated() {
                let scoped = u.startAccessingSecurityScopedResource()
                defer { if scoped { u.stopAccessingSecurityScopedResource() } }

                let name = u.lastPathComponent
                let ext = u.pathExtension.lowercased()
                let isZip = (ext == "zip")
                let accepted = isZip || isRecognizedAssetName(name, known: known)
                guard accepted else {
                    skipped += 1
                    continue
                }

                let dest = stagingDir.appendingPathComponent("\(idx)_\(name)")
                do {
                    let data = try readDataCoordinated(from: u)
                    try data.write(to: dest, options: .atomic)
                    items.append(AssetItem(rel: name, url: dest, isZip: isZip, themeHint: hint))
                    if isZip { zipCount += 1 }
                } catch {
                    copyErr += 1
                }
            }
            return (items, skipped, zipCount, copyErr)
        }.value

        if forDark {
            darkAssetItems = out.items
        } else {
            assetItems = out.items
        }
        scanning = false
        if out.items.isEmpty {
            if forDark {
                darkAssetsDisplay = "0 个可用暗黑文件"
            } else {
                assetsDisplay = "0 个可用文件"
            }
            appendLog("所选\(label)里没有能识别的皮肤素材（跳过 \(out.skipped) 个，读取失败 \(out.copyErr) 个）。\n请选 26键面板.png、顶栏.png 这类中文名，或 26.png、abj.png 这类包内原名，或直接选素材 .zip 压缩包。")
        } else if out.zipCount > 0 && out.items.count == out.zipCount {
            let names = out.items.map { $0.rel }.joined(separator: "、")
            if forDark {
                darkAssetsDisplay = "暗黑：\(names)（ZIP）"
            } else {
                assetsDisplay = "\(names)（ZIP 压缩包）"
            }
            appendLog("已选\(label)压缩包：\(names)（共 \(out.zipCount) 个，跳过 \(out.skipped) 个）。点击「生成并导出皮肤包（.bdi）」时会自动解压匹配。")
        } else {
            if forDark {
                darkAssetsDisplay = "暗黑：\(out.items.count) 个素材文件（跳过 \(out.skipped) 个）"
            } else {
                assetsDisplay = "\(out.items.count) 个素材文件（跳过 \(out.skipped) 个）"
            }
            appendLog("已选\(label)文件：\(out.items.count) 个（跳过 \(out.skipped) 个无关文件\(out.copyErr > 0 ? "，读取失败 \(out.copyErr) 个" : "")）")
        }
    }

    // MARK: - 方式 3：系统文件夹选择器（带 NSFileCoordinator）
    private func releaseScopedURL() {
        if let old = scopedURL {
            old.stopAccessingSecurityScopedResource()
            scopedURL = nil
        }
    }

    private func handlePickedFolder(_ url: URL) {
        releaseScopedURL()
        assetsDisplay = url.lastPathComponent + "（正在读取…）"
        appendLog("已选择文件夹：\(url.lastPathComponent)")
        scanning = true

        let scoped = url.startAccessingSecurityScopedResource()
        appendLog("[调试] startAccessingSecurityScopedResource = \(scoped)")
        if scoped {
            scopedURL = url
        }
        assetItems = []

        Task { await scanFolder(url) }
    }

    /// 后台遍历文件夹，配合 NSFileCoordinator 只挑能识别的皮肤素材文件。
    @MainActor
    private func scanFolder(_ url: URL) async {
        let known = themeKitKnownNames
        let out = await Task.detached(priority: .userInitiated) { () -> (items: [AssetItem], skipped: Int, coordMsg: String?) in
            var coordError: NSError?
            var result: (items: [AssetItem], skipped: Int)?
            let coordinator = NSFileCoordinator(filePresenter: nil)
            coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
                result = enumerateFolderAssets(coordinatedURL, known: known)
            }
            if let r = result {
                return (r.items, r.skipped, nil)
            }
            // 协调失败时回退直接枚举并回报错误
            let fallback = enumerateFolderAssets(url, known: known)
            return (fallback.items, fallback.skipped, coordError?.localizedDescription)
        }.value

        if let err = out.coordMsg {
            appendLog("[调试] NSFileCoordinator 提示：\(err)")
        }
        assetItems = out.items
        scanning = false
        if out.items.isEmpty {
            assetsDisplay = url.lastPathComponent + "（0 个可用文件）"
            appendLog("文件夹「\(url.lastPathComponent)」里没找到能识别的皮肤素材（跳过 \(out.skipped) 个无关文件）。\n请确认文件夹里是 26键面板.png、顶栏.png 或 26.png、abj.png 等素材。")
        } else {
            assetsDisplay = url.lastPathComponent + "（\(out.items.count) 个素材）"
            appendLog("已选素材文件夹：\(url.lastPathComponent)（找到 \(out.items.count) 个素材，跳过 \(out.skipped) 个无关文件）")
        }
    }

    // MARK: - 方式 4：外部 App 共享 /「用 ThemeKit键盘工具 打开」
    @MainActor
    private func handleIncomingURL(_ url: URL) async {
        guard auth.isAuthorized else {
            appendLog("请先完成授权验证后再导入文件")
            return
        }
        logText = "收到外部传入：\(url.lastPathComponent)"
        let scoped = url.startAccessingSecurityScopedResource()
        let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        if scoped { url.stopAccessingSecurityScopedResource() }
        if isDir {
            handlePickedFolder(url)
        } else {
            await handlePickedFiles([url])
        }
    }

    // MARK: - 生成并导出 ZIP
    @MainActor
    private func generate() async {
        guard auth.isAuthorized else {
            fail("请先完成授权验证")
            return
        }
        if busy { return }
        guard !assetItems.isEmpty || !darkAssetItems.isEmpty else {
            fail("请先选择素材文件、ZIP 或文件夹")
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

            let items = assetItems + darkAssetItems
            let payload = await Task.detached(priority: .userInitiated) { () -> (assets: [[String: String]], failed: [String]) in
                var assets: [[String: String]] = []
                var failed: [String] = []
                for it in items {
                    do {
                        let d = try readDataCoordinated(from: it.url)
                        var entry: [String: String] = ["rel": it.rel, "b64": d.base64EncodedString()]
                        if it.isZip { entry["isZip"] = "1" }
                        if !it.themeHint.isEmpty { entry["themeHint"] = it.themeHint }
                        assets.append(entry)
                    } catch {
                        failed.append(it.rel)
                    }
                }
                return (assets, failed)
            }.value

            if payload.assets.isEmpty {
                throw NSError(domain: "ThemeKit", code: 2, userInfo: [NSLocalizedDescriptionKey: "所有素材文件都读取失败（可能文件在 iCloud 里未下载，或文件夹权限已失效）"])
            }

            let options: [String: Any] = [
                "scope": "all",
                "fit": fit,
                "sync": false,
                "name": themeName.trimmingCharacters(in: .whitespacesAndNewlines),
                "writeInfo": true
            ]

            logText = "正在替换并打包（图片多或解压 ZIP 时稍等几秒）…"
            let out = try await patcher.run(baseName: "内置底包", baseData: baseData, assets: payload.assets, options: options)
            logText = out.log + (payload.failed.isEmpty ? "" : "\n[提示] \(payload.failed.count) 个文件读取失败已跳过：" + payload.failed.prefix(3).joined(separator: "、"))

            if out.matched == 0 {
                fail("没有一张素材命中底包（0 个匹配），已暂停导出。请查看日志里的「未匹配」文件名提示。")
                return
            }

            var fileName = outName.trimmingCharacters(in: .whitespacesAndNewlines)
            if fileName.isEmpty {
                let base = themeName.trimmingCharacters(in: .whitespacesAndNewlines)
                fileName = (base.isEmpty ? "ThemeKit主题" : base) + ".bdi"
            }
            let lowerName = fileName.lowercased()
            if !lowerName.hasSuffix(".bdi") && !lowerName.hasSuffix(".zip") && !lowerName.hasSuffix(".bds") {
                fileName += ".bdi"
            }

            prepareAppFolders()
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let exportDir = docs.appendingPathComponent(appExportFolderName, isDirectory: true)
            try? fm.createDirectory(at: exportDir, withIntermediateDirectories: true)
            let saved = exportDir.appendingPathComponent(fileName)
            try out.data.write(to: saved, options: .atomic)
            lastOutputURL = saved
            appendLog("成品已自动保存至：文件 → 我的 iPhone → ThemeKit键盘工具 → \(appExportFolderName) → \(fileName)")

            // 使用系统分享/存储面板（支持“存储到文件”和发微信，自签环境下比 fileExporter 更稳）
            showShare = true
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

【导入素材的 3 种方式】
1. 选择素材文件或素材 ZIP（推荐）：
   · 可直接一次多选多张素材图/音效；
   · 也可在「文件」App 里长按素材文件夹 → 点「压缩」得到 .zip，再在这里选中该 .zip 文件。
2. 从 App 文件夹读取整套素材（免压缩）：
   · 打开系统「文件」App →「我的 iPhone」→「ThemeKit键盘工具」→「放入素材」；
   · 把整个素材文件夹、散图或素材 ZIP 复制/粘贴进去；
   · 回到本 App 点「从 App 文件夹读取整套素材」即可。
3. 微信 / 文件 App 共享导入：
   · 把素材压缩成 .zip 后，点「共享」→「用 ThemeKit键盘工具 打开」。

【导出结果】
· 默认直接导出苹果百度输入法原生 .bdi 皮肤包（内置 iOS 原版底包，保留 .aiff 音效与 skin/dark/skin 目录结构）；
· 点「生成并导出皮肤包（.bdi）」后会弹出系统分享面板，可直接用百度输入法打开、点「存储到“文件”」或发给微信好友；
· 同时会自动保存一份到「文件 → 我的 iPhone → ThemeKit键盘工具 → 导出成品」。

【内置底包】
底包已内置（苹果原版乐妍底包 .bdi），不用再选底包；包里的 dark / light 两套自动一起更新。

【图片处理】
· 新图尺寸和底包不一样：自动按底包原尺寸缩放（切片坐标依赖原尺寸）。
· 导出成 jpg / webp 也可以：自动转成目标 png。
· 画图软件自动加的后缀（如“26键面板 (1).png”“26键面板副本.png”）会自动去掉。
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
  例如：我的背景.png => gnqj.png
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
        .navigationViewStyle(.stack)
    }
}
