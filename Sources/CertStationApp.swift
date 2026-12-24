import SwiftUI
import WebKit
import UIKit
import UniformTypeIdentifiers

@main
struct CertStationApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

/// 站点配置：前台、后台两个 target 通过各自 Info.plist 的 SiteURL 区分。
enum SiteConfig {
    static var url: URL {
        if let raw = Bundle.main.object(forInfoDictionaryKey: "SiteURL") as? String,
           let url = URL(string: raw), url.scheme == "https" {
            return url
        }
        return URL(string: "https://cer.oatech.cc")!
    }

    static var appName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "优签证书"
    }
}

struct AppNotice: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let isError: Bool
}

final class WebModel: ObservableObject {
    let webView: WKWebView
    @Published var progress: Double = 0
    @Published var loading = true
    @Published var failed = false
    @Published var errorMessage = ""
    @Published var notice: AppNotice?

    private var hasLoaded = false

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.scrollView.keyboardDismissMode = .interactive
        webView.scrollView.alwaysBounceVertical = true
        webView.underPageBackgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
    }

    /// onAppear 可能在页面重新挂载时再次触发，只允许首次自动加载首页。
    func loadHomeIfNeeded() {
        guard !hasLoaded else { return }
        hasLoaded = true
        loadHome()
    }

    func loadHome() {
        failed = false
        errorMessage = ""
        loading = true
        progress = 0
        let request = URLRequest(url: SiteConfig.url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30)
        webView.load(request)
    }

    func reload() {
        if webView.url == nil || failed {
            loadHome()
            return
        }
        errorMessage = ""
        loading = true
        webView.reload()
    }

    func showNotice(_ message: String, error: Bool = false) {
        let item = AppNotice(message: message, isError: error)
        DispatchQueue.main.async {
            self.notice = item
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
            guard let self, self.notice?.id == item.id else { return }
            self.notice = nil
        }
    }

    func dismissNotice() {
        notice = nil
    }
}

struct ContentView: View {
    @StateObject private var model = WebModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .top) {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()

            WebContainer(model: model)
                .ignoresSafeArea(.container, edges: .bottom)

            if model.loading && !model.failed {
                ProgressView(value: min(max(model.progress, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(Color(red: 0.14, green: 0.35, blue: 0.95))
                    .animation(.easeOut(duration: 0.2), value: model.progress)
                    .accessibilityLabel("页面加载中")
            }

            if model.failed {
                FailureView(message: model.errorMessage, retry: model.reload)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.loading)
        .animation(.easeOut(duration: 0.2), value: model.failed)
        .overlay(alignment: .bottom) { noticeView }
        .animation(.easeOut(duration: 0.2), value: model.notice)
        .onAppear { model.loadHomeIfNeeded() }
        .onChange(of: scenePhase) { phase in
            // 从后台回来且页面仍停在失败页时，自动再尝试一次。
            if phase == .active && model.failed {
                model.reload()
            }
        }
    }

    @ViewBuilder private var noticeView: some View {
        if let notice = model.notice {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(notice.isError ? Color.red : Color.green)
                Text(notice.message)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.16), radius: 18, y: 6)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .onTapGesture { model.dismissNotice() }
            .accessibilityElement(children: .combine)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

private struct FailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.accentColor.opacity(0.10))
                    .frame(width: 84, height: 84)
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            Text("页面暂时无法打开")
                .font(.title3.weight(.semibold))
            Text(message.isEmpty ? "请检查网络连接后重试" : message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 26)
            Button(action: retry) {
                Label("重新加载", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }
}

struct WebContainer: UIViewRepresentable {
    @ObservedObject var model: WebModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let webView = model.webView
        let coordinator = context.coordinator
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator

        let refresh = UIRefreshControl()
        refresh.addTarget(coordinator, action: #selector(Coordinator.refresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        coordinator.refreshControl = refresh

        coordinator.progressObserver = webView.observe(\.estimatedProgress, options: [.new]) { [weak model = self.model] _, change in
            let value = change.newValue ?? 0
            DispatchQueue.main.async {
                model?.progress = value
            }
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.progressObserver?.invalidate()
        coordinator.progressObserver = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate,
                             WKDownloadDelegate, UIDocumentPickerDelegate {
        private let model: WebModel
        var progressObserver: NSKeyValueObservation?
        weak var refreshControl: UIRefreshControl?
        private var pickerCompletion: (([URL]?) -> Void)?
        private var downloadDestinations: [ObjectIdentifier: URL] = [:]

        init(model: WebModel) { self.model = model }

        deinit {
            progressObserver?.invalidate()
        }

        @objc func refresh(_ sender: UIRefreshControl) {
            model.reload()
            // 正常情况会在 didFinish / didFail 里结束刷新；这里仅作超时兜底。
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
                self?.refreshControl?.endRefreshing()
            }
        }

        /// 需要在系统 Safari 中完成的流程：安装描述文件、itms-services 在线安装。
        private func openExternally(_ url: URL) {
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }

        private func sameSite(_ url: URL) -> Bool {
            guard let host = url.host?.lowercased(), let siteHost = SiteConfig.url.host?.lowercased() else {
                return false
            }
            return host == siteHost
        }

        /// Turnstile 等内嵌验证组件会创建 about:blank / about:srcdoc 文档。
        /// 这些是 WebView 内部的合成地址，不能当外链交给 UIApplication 或取消，否则 iframe 无法完成验证。
        private func isInlineDocumentURL(_ url: URL) -> Bool {
            guard url.scheme?.lowercased() == "about" else { return false }
            let value = url.absoluteString.lowercased()
            return value == "about:blank" || value.hasPrefix("about:blank#") ||
                value == "about:srcdoc" || value.hasPrefix("about:srcdoc#")
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            if isInlineDocumentURL(url) {
                // Cloudflare Turnstile 会在 iframe 内使用 about:blank / about:srcdoc；
                // 必须留给 WebView 内部处理，不能调用 openExternally 或 cancel。
                decisionHandler(.allow)
                return
            }
            guard scheme == "http" || scheme == "https" else {
                // itms-services / itunes / tel / mailto 等交给系统处理。
                openExternally(url)
                decisionHandler(.cancel)
                return
            }
            if url.pathExtension.lowercased() == "mobileconfig" {
                // 获取 UDID 的描述文件必须由 Safari 交给系统安装。
                openExternally(url)
                decisionHandler(.cancel)
                return
            }
            if navigationAction.navigationType == .linkActivated, !sameSite(url) {
                openExternally(url)
                decisionHandler(.cancel)
                return
            }
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.isForMainFrame, shouldDownload(navigationResponse.response) {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        private func shouldDownload(_ response: URLResponse) -> Bool {
            if let http = response as? HTTPURLResponse {
                let disposition = http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
                if disposition.contains("attachment") { return true }
            }
            let ext = response.url?.pathExtension.lowercased() ?? ""
            return ["ipa", "zip", "p12", "mobileprovision"].contains(ext)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        /// target="_blank" 链接在当前 WebView 打开，站外链接交给 Safari。
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                let scheme = url.scheme?.lowercased() ?? ""
                if isInlineDocumentURL(url) {
                    // 内部合成文档不交给系统打开；Turnstile 的正常验证在 iframe 中，不依赖新窗口。
                    return nil
                }
                if scheme == "http" || scheme == "https" {
                    if !sameSite(url) {
                        openExternally(url)
                    } else {
                        webView.load(navigationAction.request)
                    }
                } else {
                    openExternally(url)
                }
            }
            return nil
        }

        // MARK: - JavaScript 弹窗（alert / confirm / prompt）
        // WKWebView 不会自动显示 JS 弹窗。站点的删除等操作会先调用 window.confirm，
        // 如果不实现这些代理，confirm 会被直接当作取消，导致点击删除无反应。

        private func presentJavaScriptDialog(_ alert: UIAlertController,
                                             fallback: @escaping () -> Void) {
            DispatchQueue.main.async {
                guard let presenter = self.topViewController(),
                      presenter.viewIfLoaded?.window != nil else {
                    fallback()
                    return
                }
                presenter.present(alert, animated: true)
            }
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            guard !message.isEmpty else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: SiteConfig.appName, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
            presentJavaScriptDialog(alert) { completionHandler() }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = UIAlertController(title: SiteConfig.appName, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            let confirmAction = UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) }
            alert.addAction(confirmAction)
            alert.preferredAction = confirmAction
            presentJavaScriptDialog(alert) { completionHandler(false) }
        }

        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            let alert = UIAlertController(title: SiteConfig.appName, message: prompt, preferredStyle: .alert)
            alert.addTextField { field in
                field.text = defaultText
                field.autocapitalizationType = .none
                field.autocorrectionType = .no
                field.clearButtonMode = .whileEditing
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
            let confirmAction = UIAlertAction(title: "确定", style: .default) { [weak alert] _ in
                completionHandler(alert?.textFields?.first?.text ?? "")
            }
            alert.addAction(confirmAction)
            alert.preferredAction = confirmAction
            presentJavaScriptDialog(alert) { completionHandler(nil) }
        }

        // MARK: - 文件上传（<input type="file">）

        @available(iOS 18.4, *)
        func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            pickerCompletion?(nil)
            pickerCompletion = completionHandler

            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
            picker.delegate = self
            picker.allowsMultipleSelection = parameters.allowsMultipleSelection
            guard let presenter = topViewController() else {
                pickerCompletion = nil
                completionHandler(nil)
                return
            }
            presenter.present(picker, animated: true)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            let completion = pickerCompletion
            pickerCompletion = nil
            completion?(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            let completion = pickerCompletion
            pickerCompletion = nil
            completion?(nil)
        }

        private func topViewController(base: UIViewController? = nil) -> UIViewController? {
            var root = base
            if root == nil {
                let window = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap { $0.windows }
                    .first(where: { $0.isKeyWindow })
                root = window?.rootViewController
            }
            if let navigation = root as? UINavigationController {
                return topViewController(base: navigation.visibleViewController)
            }
            if let tab = root as? UITabBarController {
                return topViewController(base: tab.selectedViewController)
            }
            if let presented = root?.presentedViewController {
                return topViewController(base: presented)
            }
            return root
        }

        // MARK: - 文件下载（WKDownload）

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                      suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                model.showNotice("下载失败（HTTP \(http.statusCode)），请检查登录状态后重试", error: true)
                completionHandler(nil)
                return
            }
            guard let directory = downloadsDirectory() else {
                model.showNotice("无法创建下载目录，请稍后重试", error: true)
                completionHandler(nil)
                return
            }
            let destination = uniqueDestination(in: directory, suggestedFilename: suggestedFilename)
            downloadDestinations[ObjectIdentifier(download)] = destination
            model.showNotice("正在下载 \(destination.lastPathComponent)…")
            completionHandler(destination)
        }

        func downloadDidFinish(_ download: WKDownload) {
            guard let destination = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else {
                return
            }
            model.showNotice("下载完成：已保存到「文件」→ 我的 iPhone → \(SiteConfig.appName) → Downloads（\(destination.lastPathComponent)）")
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            downloadDestinations.removeValue(forKey: ObjectIdentifier(download))
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
            model.showNotice("下载失败，请检查网络或登录状态后重试", error: true)
        }

        private func downloadsDirectory() -> URL? {
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                return nil
            }
            let directory = documents.appendingPathComponent("Downloads", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
                return directory
            } catch {
                return nil
            }
        }

        private func uniqueDestination(in directory: URL, suggestedFilename: String) -> URL {
            let rawName = URL(fileURLWithPath: suggestedFilename).lastPathComponent
            let name = rawName.isEmpty ? "download" : rawName
            let ext = (name as NSString).pathExtension
            let base = (name as NSString).deletingPathExtension
            var candidate = directory.appendingPathComponent(name)
            var index = 1
            while FileManager.default.fileExists(atPath: candidate.path) {
                let next = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
                candidate = directory.appendingPathComponent(next)
                index += 1
            }
            return candidate
        }

        // MARK: - 页面生命周期

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.model.loading = true
                self.model.failed = false
                self.model.errorMessage = ""
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.model.loading = false
                self.model.progress = 1
                self.model.failed = false
                self.refreshControl?.endRefreshing()
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            DispatchQueue.main.async {
                self.model.loading = false
                self.model.failed = true
                self.model.errorMessage = "页面进程已中断，请点击下方按钮重新加载。"
                self.refreshControl?.endRefreshing()
            }
        }

        private func handle(_ error: Error) {
            let ns = error as NSError
            // 用户主动取消（例如跳转 Safari）或策略取消不当作失败展示。
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
            if ns.domain == "WebKitErrorDomain" && (ns.code == 102 || ns.code == 101) { return }

            var message = "页面加载失败，请检查网络后重试。"
            if ns.domain == NSURLErrorDomain {
                switch ns.code {
                case NSURLErrorNotConnectedToInternet:
                    message = "当前没有网络连接，请检查 Wi-Fi 或蜂窝网络后重试。"
                case NSURLErrorTimedOut:
                    message = "连接超时，请检查网络后重试。"
                case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
                    message = "无法连接到服务器，请稍后重试。"
                case NSURLErrorNetworkConnectionLost:
                    message = "网络连接中断，请重试。"
                case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateUntrusted,
                     NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid,
                     NSURLErrorServerCertificateHasUnknownRoot:
                    message = "安全连接失败，请稍后重试。"
                default:
                    break
                }
            }
            DispatchQueue.main.async {
                self.model.loading = false
                self.model.failed = true
                self.model.errorMessage = message
                self.refreshControl?.endRefreshing()
            }
        }
    }
}
