import SwiftUI
import WebKit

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
}

final class WebModel: ObservableObject {
    let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    @Published var progress: Double = 0
    @Published var loading = true
    @Published var failed = false

    func loadHome() {
        failed = false
        webView.load(URLRequest(url: SiteConfig.url))
    }

    func reload() {
        failed = false
        if webView.url == nil { loadHome() } else { webView.reload() }
    }
}

struct ContentView: View {
    @StateObject private var model = WebModel()

    var body: some View {
        ZStack(alignment: .top) {
            WebContainer(model: model)
                .ignoresSafeArea(.container, edges: .bottom)
            if model.loading && !model.failed {
                ProgressView(value: model.progress)
                    .progressViewStyle(.linear)
            }
            if model.failed {
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark").font(.system(size: 44))
                    Text("页面加载失败").font(.headline)
                    Text("请检查网络后重试").font(.subheadline).foregroundStyle(.secondary)
                    Button("重新加载") { model.reload() }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemBackground))
            }
        }
        .onAppear { model.loadHome() }
    }
}

struct WebContainer: UIViewRepresentable {
    @ObservedObject var model: WebModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let webView = model.webView
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic

        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.refresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        context.coordinator.progressObserver = webView.observe(\.estimatedProgress, options: [.new]) { _, change in
            DispatchQueue.main.async {
                self.model.progress = change.newValue ?? 0
            }
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let model: WebModel
        var progressObserver: NSKeyValueObservation?

        init(model: WebModel) { self.model = model }

        @objc func refresh(_ sender: UIRefreshControl) {
            model.webView.reload()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { sender.endRefreshing() }
        }

        /// 需要在系统 Safari 中完成的流程：安装描述文件、itms-services 在线安装。
        private func openExternally(_ url: URL) {
            DispatchQueue.main.async { UIApplication.shared.open(url) }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                // itms-services / itunes / tel 等交给系统处理。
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
            if navigationAction.navigationType == .linkActivated,
               let host = url.host, let siteHost = SiteConfig.url.host,
               host != siteHost {
                openExternally(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        /// target="_blank" 链接在当前 WebView 打开，避免点击无反应。
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let request = Optional(navigationAction.request) {
                webView.load(request)
            }
            return nil
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async { self.model.loading = true; self.model.failed = false }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.model.loading = false; self.model.progress = 1 }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        private func handle(_ error: Error) {
            // 用户主动取消（例如跳转 Safari）不当作失败展示。
            if (error as NSError).code == NSURLErrorCancelled { return }
            DispatchQueue.main.async { self.model.loading = false; self.model.failed = true }
        }
    }
}
