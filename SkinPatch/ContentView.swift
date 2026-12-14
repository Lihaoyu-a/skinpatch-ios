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

    @State private var baseName = ""
    @State private var baseTmpName = ""
    @State private var assetsTmpDir = ""
    @State private var assetsDisplay = ""
    @State private var showBasePicker = false
    @State private var showAssetsPicker = false

    @State private var themeName = ""
    @State private var scope = "all"
    @State private var fit = true
    @State private var sync = false
    @State private var writeInfo = true
    @State private var outName = ""

    @State private var busy = false
    @State private var logText = ""
    @State private var alertMessage = ""
    @State private var showAlertFlag = false

    @State private var exportDocument: ZipDocument? = nil
    @State private var exportFileName = ""
    @State private var showExporter = false
    @State private var lastOutputURL: URL? = nil
    @State private var showShare = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("① 底包")) {
                    Button {
                        showBasePicker = true
                    } label: {
                        HStack {
                            Text(baseName.isEmpty ? "选择 .bds / .zip 底包" : baseName)
                            Spacer()
                            Image(systemName: "folder")
                        }
                    }
                }

                Section(header: Text("② 素材文件夹（作者导出完全部图后放这里）")) {
                    Button {
                        showAssetsPicker = true
                    } label: {
                        HStack {
                            Text(assetsDisplay.isEmpty ? "选择素材文件夹" : assetsDisplay)
                            Spacer()
                            Image(systemName: "folder.badge.plus")
                        }
                    }
                    TextField("主题名（可选，写入 Info.txt）", text: $themeName)
                    Picker("应用到", selection: $scope) {
                        Text("全部主题").tag("all")
                        Text("dark").tag("dark")
                        Text("light").tag("light")
                    }
                    .pickerStyle(.segmented)
                    Toggle("按底包尺寸缩放图片", isOn: $fit)
                    Toggle("同名组同步替换", isOn: $sync)
                    Toggle("写入主题名", isOn: $writeInfo)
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
                    .disabled(busy || baseTmpName.isEmpty || assetsTmpDir.isEmpty)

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
                    .frame(minHeight: 120, maxHeight: 260)
                }

                // 网页引擎挂在背景里
            }
            .background(
                // 隐藏的网页引擎，固定在视图树里（不随列表滚动被回收）
                PatcherWebView(controller: patcher)
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                    .allowsHitTesting(false)
            )
            .navigationTitle("皮肤一键换装")
            .fileImporter(isPresented: $showBasePicker, allowedContentTypes: [.data, .zip], allowsMultipleSelection: false) { result in
                handleBasePick(result)
            }
            .fileImporter(isPresented: $showAssetsPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                handleAssetsPick(result)
            }
            .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .zip, defaultFilename: exportFileName) { result in
                switch result {
                case .success(let url):
                    logText += "\n已导出到：" + url.lastPathComponent
                case .failure(let error):
                    logText += "\n已留在 App 的「文件 → 我的 iPhone → 皮肤换装」里（导出面板：" + error.localizedDescription + "）"
                }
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
    }

    // MARK: - 选择底包
    private func handleBasePick(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let fm = FileManager.default
            let work = fm.temporaryDirectory.appendingPathComponent("skinpatch_work", isDirectory: true)
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            let ext = url.pathExtension.isEmpty ? "bds" : url.pathExtension
            let tmp = work.appendingPathComponent("base." + ext)
            try? fm.removeItem(at: tmp)
            try data.write(to: tmp)
            baseName = url.lastPathComponent
            baseTmpName = tmp.lastPathComponent
            if outName.isEmpty {
                outName = url.deletingPathExtension().lastPathComponent + "_换装.zip"
            }
            logText = "已选底包：" + url.lastPathComponent
        } catch {
            fail(error)
        }
    }

    // MARK: - 选择素材文件夹（整个复制到沙盒）
    private func handleAssetsPick(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let fm = FileManager.default
            let work = fm.temporaryDirectory.appendingPathComponent("skinpatch_work", isDirectory: true)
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
        guard !baseTmpName.isEmpty, !assetsTmpDir.isEmpty else {
            fail("请先选择底包和素材文件夹")
            return
        }
        busy = true
        defer { busy = false }
        logText = "正在准备…"
        do {
            let fm = FileManager.default
            let work = fm.temporaryDirectory.appendingPathComponent("skinpatch_work", isDirectory: true)
            let baseData = try Data(contentsOf: work.appendingPathComponent(baseTmpName))
            let assetsDir = work.appendingPathComponent(assetsTmpDir, isDirectory: true)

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
                "scope": scope,
                "fit": fit,
                "sync": sync,
                "name": writeInfo ? themeName : "",
                "writeInfo": writeInfo
            ]

            logText = "正在替换并打包（图片多时稍等几秒）…"
            let out = try await patcher.run(baseName: baseName, baseData: baseData, assets: assets, options: options)
            logText = out.log

            var fileName = outName.trimmingCharacters(in: .whitespacesAndNewlines)
            if fileName.isEmpty { fileName = "换装输出.zip" }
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
