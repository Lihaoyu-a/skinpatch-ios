import SwiftUI
import WebKit

/// 隐藏的 WKWebView：里面跑 jszip + skin_patch.js 换装引擎。
final class PatcherController: ObservableObject {
    weak var webView: WKWebView?
    @Published var isReady = false

    func run(baseName: String, baseData: Data, assets: [[String: String]], options: [String: Any]) async throws -> (data: Data, log: String) {
        if !isReady {
            for _ in 0..<50 {
                if isReady { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        guard let webView = webView, isReady else {
            throw NSError(domain: "SkinPatch", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "内部页面还没加载好，请稍候再试"])
        }
        let script = """
        const r = await window.skinPatch(baseName, baseB64, assets, options);
        return JSON.stringify(r);
        """
        let args: [String: Any] = [
            "baseName": baseName,
            "baseB64": baseData.base64EncodedString(),
            "assets": assets,
            "options": options
        ]
        let result: Any = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Any, Error>) in
            webView.callAsyncJavaScript(script, arguments: args, in: nil, in: .page) { res in
                switch res {
                case .success(let v):
                    cont.resume(returning: v)
                case .failure(let e):
                    cont.resume(throwing: e)
                }
            }
        }
        guard let s = result as? String,
              let d = s.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let b64 = obj["b64"] as? String,
              let out = Data(base64Encoded: b64) else {
            throw NSError(domain: "SkinPatch", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "打包结果解析失败"])
        }
        return (out, (obj["log"] as? String) ?? "")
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
        if let dir = Bundle.main.url(forResource: "Web", withExtension: nil) {
            let html = dir.appendingPathComponent("patcher.html")
            webView.loadFileURL(html, allowingReadAccessTo: dir)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let controller: PatcherController
        init(controller: PatcherController) { self.controller = controller }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.isReady = true
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            controller.isReady = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            controller.isReady = false
        }
    }
}
