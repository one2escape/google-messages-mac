import Cocoa
import UserNotifications
import WebKit

/// Bridges web notifications, popups, external links, file uploads, and media permissions
/// between WKWebView and native macOS APIs.
final class WebBridge: NSObject, WKScriptMessageHandler, UNUserNotificationCenterDelegate, WKNavigationDelegate, WKUIDelegate {
    weak var mainWindow: NSWindow?
    weak var webView: WKWebView?
    private var popupWindows: [NSWindow] = []

    /// JavaScript injected at document start to intercept browser Notification API calls
    /// and forward them to macOS UNUserNotificationCenter.
    static let notificationScriptSource = """
    (function() {
        const NativeNotification = window.Notification;
        const activeNotifications = new Map();

        class MacNotification {
            static permission = 'granted';

            static requestPermission(callback) {
                const result = Promise.resolve('granted');
                if (typeof callback === 'function') {
                    callback('granted');
                }
                return result;
            }

            constructor(title, options = {}) {
                this.title = String(title || 'Google Messages');
                this.body = options.body ? String(options.body) : '';
                this.tag = options.tag ? String(options.tag) : ('msg-' + Date.now() + '-' + Math.random().toString(36).slice(2));
                this.icon = options.icon ? String(options.icon) : '';
                this.onclick = null;
                this.onclose = null;
                this.onerror = null;
                this.onshow = null;

                activeNotifications.set(this.tag, this);

                try {
                    window.webkit.messageHandlers.notificationBridge.postMessage({
                        action: 'show',
                        title: this.title,
                        body: this.body,
                        tag: this.tag
                    });
                    if (typeof this.onshow === 'function') {
                        setTimeout(() => this.onshow(new Event('show')), 0);
                    }
                } catch (err) {
                    if (typeof this.onerror === 'function') {
                        this.onerror(new Event('error'));
                    }
                }
            }

            close() {
                activeNotifications.delete(this.tag);
                try {
                    window.webkit.messageHandlers.notificationBridge.postMessage({
                        action: 'close',
                        tag: this.tag
                    });
                } catch (_) {}
                if (typeof this.onclose === 'function') {
                    this.onclose(new Event('close'));
                }
            }
        }

        window.__macNotificationClick = function(tag) {
            const instance = activeNotifications.get(tag);
            if (instance && typeof instance.onclick === 'function') {
                instance.onclick(new Event('click'));
            }
        };

        try {
            Object.defineProperty(window, 'Notification', {
                value: MacNotification,
                writable: true,
                configurable: true
            });
        } catch (_) {
            window.Notification = MacNotification;
        }
    })();
    """

    func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                NSLog("Notification authorization error: \(error.localizedDescription)")
            } else {
                NSLog("Notification authorization granted: \(granted)")
            }
        }
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "notificationBridge",
              let payload = message.body as? [String: Any],
              let action = payload["action"] as? String else {
            return
        }

        let tag = (payload["tag"] as? String) ?? UUID().uuidString

        if action == "close" {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [tag])
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [tag])
            return
        }

        if action == "show" {
            let title = (payload["title"] as? String) ?? "Google Messages"
            let body = (payload["body"] as? String) ?? ""

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.userInfo = ["tag": tag]

            let request = UNNotificationRequest(identifier: tag, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request) { error in
                if let error = error {
                    NSLog("Failed to deliver notification: \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            let isWindowFocused = NSApp.isActive && (self?.mainWindow?.isKeyWindow ?? false) && (self?.mainWindow?.isVisible ?? false)
            if isWindowFocused {
                completionHandler([])
            } else {
                completionHandler([.banner, .sound])
            }
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let tag = response.notification.request.content.userInfo["tag"] as? String
        DispatchQueue.main.async { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.mainWindow?.makeKeyAndOrderFront(nil)
            if let tag = tag,
               let escaped = tag.addingPercentEncoding(withAllowedCharacters: .alphanumerics) {
                self?.webView?.evaluateJavaScript("window.__macNotificationClick && window.__macNotificationClick(decodeURIComponent('\(escaped)'));", completionHandler: nil)
            }
            completionHandler()
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        if let host = url.host?.lowercased() {
            let isInternalHost = host == "messages.google.com"
                || host.hasSuffix(".google.com")
                || host == "accounts.youtube.com"
                || host.hasSuffix(".gstatic.com")
                || host.hasSuffix(".googleusercontent.com")

            // Open non-Google external links clicked by the user in their default browser
            if !isInternalHost && navigationAction.navigationType == .linkActivated {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
        }

        decisionHandler(.allow)
    }

    // MARK: - WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }

        // If it's an external link (not Google auth/messages), open in default browser
        if let host = url.host?.lowercased(),
           !(host == "messages.google.com" || host.hasSuffix(".google.com") || host == "accounts.youtube.com") {
            NSWorkspace.shared.open(url)
            return nil
        }

        // Open Google Sign-In / OAuth popups in a child window sharing the same data store
        let popupWebView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 680), configuration: configuration)
        popupWebView.uiDelegate = self
        popupWebView.navigationDelegate = self
        popupWebView.customUserAgent = webView.customUserAgent

        let popupWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 680),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        popupWindow.title = "Sign in - Google Messages"
        popupWindow.contentView = popupWebView
        popupWindow.center()
        popupWindow.isReleasedWhenClosed = false
        popupWindow.makeKeyAndOrderFront(nil)

        popupWindows.append(popupWindow)
        return popupWebView
    }

    func webViewDidClose(_ webView: WKWebView) {
        if let window = webView.window, window !== mainWindow {
            window.close()
            popupWindows.removeAll { $0 === window }
        }
    }

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true

        if let window = mainWindow {
            panel.beginSheetModal(for: window) { response in
                completionHandler(response == .OK ? panel.urls : nil)
            }
        } else {
            let response = panel.runModal()
            completionHandler(response == .OK ? panel.urls : nil)
        }
    }

    @available(macOS 12.0, *)
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        if origin.host == "messages.google.com" {
            decisionHandler(.grant)
        } else {
            decisionHandler(.prompt)
        }
    }
}
