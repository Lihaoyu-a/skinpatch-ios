import SwiftUI
import WebKit

/// 隐藏的 WKWebView：里面跑 jszip + skin_patch.js 换装引擎。
final class PatcherController: ObservableObject {
    weak var webView: WKWebView?
    @Published var isReady = false

    func run(baseName: String, baseData: Data, assets: [[String: String]], options: [String: Any]) async throws -> (data: Data, log: String, matched: Int) {
        // 先在后台完成 base64 编码，避免阻塞主线程
        let baseB64 = await Task.detached(priority: .userInitiated) {
            baseData.base64EncodedString()
        }.value

        // 等待 WKWebView 加载完成（在主线程读取 isReady）
        var ready = await MainActor.run { self.isReady }
        if !ready {
            for _ in 0..<50 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                ready = await MainActor.run { self.isReady }
                if ready { break }
            }
        }

        let script = """
        const r = await window.skinPatch(baseName, baseB64, assets, options);
        return JSON.stringify(r);
        """
        let args: [String: Any] = [
            "baseName": baseName,
            "baseB64": baseB64,
            "assets": assets,
            "options": options
        ]

        // 关键修复：WKWebView.callAsyncJavaScript 必须在主线程调用！
        // 此前非 @MainActor 的 async 函数在后台线程执行，直接调 webView.callAsyncJavaScript 会触发 WebKit 主线程断言闪退。
        let result: Any = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Any, Error>) in
            DispatchQueue.main.async {
                guard let webView = self.webView, self.isReady else {
                    cont.resume(throwing: NSError(
                        domain: "SkinPatch",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "内部页面还没加载好，请稍候再试"]
                    ))
                    return
                }
                webView.callAsyncJavaScript(script, arguments: args, in: nil, in: .page) { res in
                    switch res {
                    case .success(let v):
                        cont.resume(returning: v)
                    case .failure(let e):
                        cont.resume(throwing: e)
                    }
                }
            }
        }

        // 在后台解析 JSON 与 base64
        return try await Task.detached(priority: .userInitiated) { () -> (Data, String, Int) in
            guard let s = result as? String,
                  let d = s.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let b64 = obj["b64"] as? String,
                  let out = Data(base64Encoded: b64) else {
                throw NSError(
                    domain: "SkinPatch",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "打包结果解析失败"]
                )
            }
            let matched = (obj["matched"] as? Int) ?? (obj["replaced"] as? Int) ?? 0
            return (out, (obj["log"] as? String) ?? "", matched)
        }.value
    }
}

struct PatcherWebView: UIViewRepresentable {
    @ObservedObject var controller: PatcherController

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        controller.webView = webView
        loadPatcherHTML(in: webView)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    private func loadPatcherHTML(in webView: WKWebView) {
        if let dir = Bundle.main.url(forResource: "Web", withExtension: nil) {
            let html = dir.appendingPathComponent("patcher.html")
            webView.loadFileURL(html, allowingReadAccessTo: dir)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let controller: PatcherController
        init(controller: PatcherController) { self.controller = controller }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.controller.isReady = true
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.controller.isReady = false
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.controller.isReady = false
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            DispatchQueue.main.async {
                self.controller.isReady = false
                if let dir = Bundle.main.url(forResource: "Web", withExtension: nil) {
                    let html = dir.appendingPathComponent("patcher.html")
                    webView.loadFileURL(html, allowingReadAccessTo: dir)
                }
            }
        }
    }
}
