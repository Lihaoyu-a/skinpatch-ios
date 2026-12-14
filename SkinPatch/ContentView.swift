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

struct ContentView: View {
    @StateObject private var patcher = PatcherController()

    @State private var assetsTmpDir = ""
    @State private var assetsDisplay = ""
    @State private var showAssetsPicker = false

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
                    Text("底包已内置（乐妍底包），不用再选底包；dark / light 两套自动一起更新。文件名用中文角色名或包内原名都认：26键面板.png、顶栏.png、预览图.png、按键音.aiff …")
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
                    .disabled(busy || assetsTmpDir.isEmpty)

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
            .fileImporter(isPresented: $showAssetsPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                handleAssetsPick(result)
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

    // MARK: - 选择素材文件夹（整个复制到沙盒）
    private func handleAssetsPick(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let fm = FileManager.default
            let work = fm.temporaryDirectory.appendingPathComponent("themekit_work", isDirectory: true)
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            let dest = work.appendingPathComponent("assets", isDirectory: true)
            try? fm.removeItem(at: dest)
            try fm.createDirectory(at: dest, withIntermediateDirectories: true)

            let basePath = url.standardizedFileURL.path
            var count = 0
            var lastErr = ""
            if let en = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                for case let f as URL in en {
                    let vals = try? f.resourceValues(forKeys: [.isRegularFileKey])
                    guard vals?.isRegularFile == true else { continue }
                    let full = f.standardizedFileURL.path
                    guard full.hasPrefix(basePath + "/") else { continue }
                    let rel = String(full.dropFirst(basePath.count + 1))
                    let target = dest.appendingPathComponent(rel)
                    do {
                        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try fm.copyItem(at: f, to: target)
                        count += 1
                    } catch {
                        lastErr = error.localizedDescription
                    }
                }
            }
            assetsTmpDir = "assets"
            assetsDisplay = url.lastPathComponent + "（\(count) 个文件）"
            logText = "已选素材文件夹：" + assetsDisplay + (lastErr.isEmpty ? "" : "\n部分文件复制失败：" + lastErr)
        } catch {
            fail(error)
        }
    }

    // MARK: - 生成并导出 ZIP
    @MainActor
    private func generate() async {
        if busy { return }
        guard !assetsTmpDir.isEmpty else {
            fail("请先选择素材文件夹")
            return
        }
        busy = true
        defer { busy = false }
        logText = "正在准备…"
        do {
            let fm = FileManager.default
            guard let webDir = Bundle.main.url(forResource: "Web", withExtension: nil) else {
                throw NSError(domain: "ThemeKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "内置资源缺失（Web 目录）"])
            }
            let baseData = try Data(contentsOf: webDir.appendingPathComponent("base.bds"))
            let assetsDir = fm.temporaryDirectory.appendingPathComponent("themekit_work/assets", isDirectory: true)

            var assets: [[String: String]] = []
            if let en = fm.enumerator(at: assetsDir, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                for case let f as URL in en {
                    let vals = try? f.resourceValues(forKeys: [.isRegularFileKey])
                    guard vals?.isRegularFile == true else { continue }
                    let rel = f.path.replacingOccurrences(of: assetsDir.path + "/", with: "")
                    let d = try Data(contentsOf: f)
                    assets.append(["rel": rel, "b64": d.base64EncodedString()])
                }
            }

            let options: [String: Any] = [
                "scope": "all",
                "fit": fit,
                "sync": false,
                "name": themeName.trimmingCharacters(in: .whitespacesAndNewlines),
                "writeInfo": true
            ]

            logText = "正在替换并打包（图片多时稍等几秒）…"
            let out = try await patcher.run(baseName: "内置底包", baseData: baseData, assets: assets, options: options)
            logText = out.log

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
