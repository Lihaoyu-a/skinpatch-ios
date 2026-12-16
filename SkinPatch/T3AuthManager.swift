import Foundation
import UIKit

/// T3 网络授权验证管理器（对接 T3Verify RSA + HEX 算法、卡密自动登录与 60 秒心跳验证）
final class T3AuthManager: ObservableObject {
    // ============================================================
    // T3 程序配置（来自 T3Example_iOS_Dialog/main.m）
    // ============================================================
    private static let localVersion = "1000"
    private static let heartbeatInterval: TimeInterval = 60.0
    private static let maxHeartbeatFail = 5
    private static let prefKeyCard = "t3_saved_card"

    private static let loginCode = "099EF2B5D29E6125"
    private static let noticeCode = "95EFD0A189551D08"
    private static let versionCode = "7F2C167471012C12"
    private static let heartbeatCode = "0BF4DCD9099D73D5"
    private static let appKey = "74058d0e29ddbd0e12cf0195a10ac334"
    private static let rsaPublicKey = """
    -----BEGIN PUBLIC KEY-----
    MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDJAKRYm3JWhuggqPY6immJbTGD
    jAnnvvDwEu6DxU2R8K3rWFW8K4KbAB9g4ccu77VcmQ+Azbtv1mJHl9J0ujYQP1fD
    gKmZFHL8TwEl4np/U2uYLFEBdrCpTPcc8hoZXkFabxVMqrHoZadFgtwXzplyDPfx
    F/jnkUKaLXdcnmf33QIDAQAB
    -----END PUBLIC KEY-----
    """

    @Published var isAuthorized = false
    @Published var endTimeText = ""
    @Published var statusNote = "等待授权验证…"

    private var verify: T3Verify?
    private var verifyDialog: T3VerifyDialog?
    private var heartbeatTimer: Timer?
    private var heartbeatFailCount = 0
    private var savedCard = ""
    private var savedStateCode = ""
    private var hasStarted = false

    func startIfNeeded() {
        DispatchQueue.main.async {
            guard !self.hasStarted else { return }
            self.hasStarted = true
            self.beginAuthFlowWhenWindowReady(attempt: 0)
        }
    }

    /// 手动切换/退出当前卡密并重新弹出验证窗口
    func logoutAndReverify() {
        DispatchQueue.main.async {
            self.stopHeartbeat()
            self.clearCard()
            self.savedCard = ""
            self.savedStateCode = ""
            self.endTimeText = ""
            self.isAuthorized = false
            self.statusNote = "请重新输入卡密验证"
            self.showVerifyDialog()
        }
    }

    private func beginAuthFlowWhenWindowReady(attempt: Int) {
        if Self.hostViewController() == nil {
            if attempt < 30 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.beginAuthFlowWhenWindowReady(attempt: attempt + 1)
                }
            }
            return
        }
        initSDK()
        if let localCard = loadCard(), !localCard.isEmpty {
            tryAutoLogin(card: localCard)
        } else {
            showVerifyDialog()
        }
    }

    // MARK: - SDK 初始化
    private func initSDK() {
        let sdk = T3Verify()
        self.verify = sdk
        if let errMsg = T3AuthHelper.configureRsa(
            sdk,
            loginCode: Self.loginCode,
            noticeCode: Self.noticeCode,
            versionCode: Self.versionCode,
            heartbeatCode: Self.heartbeatCode,
            appkey: Self.appKey,
            rsaPublicKey: Self.rsaPublicKey
        ) {
            self.statusNote = "初始化失败：\(errMsg)"
            presentAlert(title: "初始化失败", message: errMsg)
        }
    }

    // MARK: - 卡密本地存储
    private func saveCard(_ card: String) {
        UserDefaults.standard.set(card, forKey: Self.prefKeyCard)
        UserDefaults.standard.synchronize()
    }

    private func loadCard() -> String? {
        UserDefaults.standard.string(forKey: Self.prefKeyCard)
    }

    private func clearCard() {
        UserDefaults.standard.removeObject(forKey: Self.prefKeyCard)
        UserDefaults.standard.synchronize()
    }

    // MARK: - 自动登录
    private func tryAutoLogin(card: String) {
        guard let sdk = verify else {
            showVerifyDialog()
            return
        }
        statusNote = "正在自动登录…"
        let loading = UIAlertController(title: nil, message: "正在自动登录...", preferredStyle: .alert)
        let host = Self.topViewController()
        host?.present(loading, animated: true)

        let machineCode = T3Verify.getMachineCode()
        DispatchQueue.global(qos: .default).async {
            let result = T3AuthHelper.login(sdk, kami: card, imei: machineCode)
            DispatchQueue.main.async {
                let handleResult = {
                    if result.success {
                        let sc = result.statecode ?? ""
                        self.onLoginSuccess(card: card, stateCode: sc, result: result)
                    } else {
                        self.clearCard()
                        self.isAuthorized = false
                        self.statusNote = "自动登录失败：\(result.error ?? "未知错误")"
                        let alert = UIAlertController(
                            title: "自动登录失败",
                            message: result.error ?? "请重新输入卡密",
                            preferredStyle: .alert
                        )
                        alert.addAction(UIAlertAction(title: "手动输入", style: .default) { _ in
                            self.showVerifyDialog()
                        })
                        Self.topViewController()?.present(alert, animated: true)
                    }
                }
                if loading.presentingViewController != nil {
                    loading.dismiss(animated: true, completion: handleResult)
                } else {
                    handleResult()
                }
            }
        }
    }

    // MARK: - 显示浮动验证弹窗
    private func showVerifyDialog() {
        guard let sdk = verify, let host = Self.hostViewController() else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self.showVerifyDialog()
            }
            return
        }
        let dialog = T3VerifyDialog(verify: sdk, localVersion: Self.localVersion)
        dialog.onLoginSuccess = { [weak self] result, card, stateCode in
            guard let self = self else { return }
            self.saveCard(card)
            self.onLoginSuccess(card: card, stateCode: stateCode, result: result)
        }
        self.verifyDialog = dialog
        T3AuthHelper.presentDialog(dialog, in: host)
    }

    // MARK: - 登录成功 & 心跳
    private func onLoginSuccess(card: String, stateCode: String, result: T3LoginResult) {
        self.savedCard = card
        self.savedStateCode = stateCode
        self.endTimeText = result.endTime ?? ""
        self.isAuthorized = true
        self.verifyDialog = nil
        if let end = result.endTime, !end.isEmpty {
            self.statusNote = "已授权 · 到期：\(end)"
        } else {
            self.statusNote = "已授权"
        }
        startHeartbeat()
    }

    private func startHeartbeat() {
        stopHeartbeat()
        heartbeatFailCount = 0
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: Self.heartbeatInterval, repeats: true) { [weak self] _ in
            self?.doHeartbeat()
        }
    }

    private func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }

    private func doHeartbeat() {
        guard let sdk = verify, !savedCard.isEmpty else { return }
        let card = savedCard
        let sc = savedStateCode
        DispatchQueue.global(qos: .default).async {
            let hbResult = T3AuthHelper.heartbeat(sdk, kami: card, statecode: sc)
            DispatchQueue.main.async {
                if hbResult.success {
                    self.heartbeatFailCount = 0
                } else {
                    self.heartbeatFailCount += 1
                    if self.heartbeatFailCount >= Self.maxHeartbeatFail {
                        self.stopHeartbeat()
                        self.clearCard()
                        self.isAuthorized = false
                        let alert = UIAlertController(
                            title: "心跳验证失败",
                            message: "连续失败 \(Self.maxHeartbeatFail) 次，程序将退出",
                            preferredStyle: .alert
                        )
                        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
                            exit(0)
                        })
                        Self.topViewController()?.present(alert, animated: true)
                    }
                }
            }
        }
    }

    // MARK: - Window / ViewController 工具
    private func presentAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "确定", style: .default))
        Self.topViewController()?.present(alert, animated: true)
    }

    private static func hostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let windows = activeScene?.windows ?? scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first(where: { !$0.isHidden }) ?? windows.first
        return window?.rootViewController
    }

    private static func topViewController() -> UIViewController? {
        var top = hostViewController()
        while let p = top?.presentedViewController, !p.isBeingDismissed {
            top = p
        }
        return top
    }

    deinit {
        stopHeartbeat()
    }
}
