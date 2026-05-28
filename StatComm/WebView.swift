import UIKit
import WebKit
import OneSignalFramework

class WebView: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, ChannelSelectDelegate {

    @IBOutlet weak var channelNameLabel: UILabel!
    @IBOutlet weak var webView: WKWebView!
    @IBOutlet weak var pttButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyBase(to: view)
        setupWebView()
        setupChannelLabelTap()
        setupPTTButton()
        validateSessionAndLoadWeb()
        attemptLiveKitReconnect()
        updateRadioUI(connected: false, name: "Radio Disconnected")
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTalkButtonAvailability(_:)),
            name: Notification.Name("TalkButtonAvailabilityChanged"),
            object: nil
        )
        
        // 💥 The 3 essential settings that MUST be set
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.alpha = 1.0
        webView.isUserInteractionEnabled = true

        // 💥 Required for overlays to work
        webView.scrollView.isScrollEnabled = true
        webView.scrollView.bounces = false

        // JavaScript support
        webView.configuration.preferences.javaScriptEnabled = true
        webView.configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView.configuration.allowsInlineMediaPlayback = true

    }

    // MARK: - ChannelSelectDelegate

    func didSelectChannel(name: String) {
        print("✅ WebView: selected channel \(name)")
        updateRadioUI(connected: true, name: name)
        pttButton.isEnabled = true
        saveLiveKitToken()
    }

    func didConnectToDefaultChannel(name: String) {
        print("✅ WebView: connected to default channel \(name)")
        updateRadioUI(connected: true, name: name)
        pttButton.isEnabled = true
        saveLiveKitToken()
    }

    func didDisconnect() {
        print("❌ WebView: disconnected from LiveKit")
        updateRadioUI(connected: false, name: "Radio Disconnected")
        pttButton.isEnabled = false
    }

    // MARK: - Setup Methods

    func setupWebView() {
        webView.configuration.userContentController.add(self, name: "logoutHandler")
    }

    func setupChannelLabelTap() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(channelLabelTapped))
        channelNameLabel.isUserInteractionEnabled = true
        channelNameLabel.addGestureRecognizer(tapGesture)
    }

    func setupPTTButton() {
        pttButton.addTarget(self, action: #selector(pttRelease(_:)), for: [.touchUpOutside, .touchCancel])
    }

    // MARK: - Token & Session

    func validateSessionAndLoadWeb() {
        Task {
            let isValid = await StatCommAPI.shared.validateToken()
            await MainActor.run {
                if isValid {
                    self.loadWebViewWithToken()
                } else {
                    self.showLoginOrAlert()
                }
            }
        }
    }

    func loadWebViewWithToken() {
        guard let token = SecureStore.loginToken,
              let url = URL(string: "https://app.statcomm.net") else {
            print("❌ Could not load web view — missing token or URL")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        webView.navigationDelegate = self
        webView.load(request)
    }

    // MARK: - LiveKit Reconnect

    func attemptLiveKitReconnect() {
        let shouldReconnect = UserDefaults.standard.bool(forKey: "liveKitWasManuallyConnected")
        guard shouldReconnect else {
            print("🔕 Skipping LiveKit reconnect")
            return
        }

        Task {
            let id = UserDefaults.standard.object(forKey: "radioChannel") as? Int ?? 0
            await StatCommAPI.shared.connectToLiveKit(
                channelId: String(id),
                onConnected: { channel in
                    print("✅ Reconnected to LiveKit: \(channel ?? "Unknown")")
                    Task { @MainActor in
                        self.didConnectToDefaultChannel(name: channel ?? "Unknown")
                    }
                },
                onFailure: {
                    print("❌ LiveKit connection failed")
                    Task { @MainActor in
                        self.didDisconnect()
                    }
                }
            )
        }
    }

    func saveLiveKitToken() {
        if let token = StatCommAPI.shared.currentToken {
            UserDefaults.standard.set(token, forKey: "livekitToken")
        }
    }

    // MARK: - Navigation

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if segue.identifier == "showChannelSelect" {
            if let nav = segue.destination as? UINavigationController,
               let channelVC = nav.topViewController as? ChannelSelect {
                channelVC.delegate = self
            } else if let channelVC = segue.destination as? ChannelSelect {
                channelVC.delegate = self
            }
        }
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "logoutHandler" {
            handleLogout()
        }
    }

    func handleLogout() {
        print("📢 JavaScript triggered logout")
        SecureStore.clearSession()
        if let appDomain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: appDomain)
        }
        UserDefaults.standard.synchronize()
        OneSignal.logout()
        DispatchQueue.main.async {
            self.performSegue(withIdentifier: "logoutSegue", sender: self)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "logoutHandler")
    }

    // MARK: - UI Interactions

    @objc func channelLabelTapped() {
        print("📡 Channel label tapped")
        performSegue(withIdentifier: "showChannelSelect", sender: self)
    }
    
    @objc func handleTalkButtonAvailability(_ notification: Notification) {
        if let enabled = notification.userInfo?["enabled"] as? Bool {
            pttButton.isEnabled = enabled
            pttButton.alpha = enabled ? 1.0 : 0.5
        }
    }

    @IBAction func pttPress(_ sender: Any) {
        StatCommAPI.shared.pttPress()
        channelNameLabel.backgroundColor = AppTheme.danger
    }

    @IBAction func pttRelease(_ sender: Any) {
        StatCommAPI.shared.pttRelease()
        channelNameLabel.backgroundColor = AppTheme.primary
    }

    private func updateRadioUI(connected: Bool, name: String) {
        channelNameLabel.text = name
        AppTheme.styleStatusLabel(channelNameLabel, connected: connected)
        AppTheme.stylePrimaryButton(pttButton, title: "TALK")
        pttButton.backgroundColor = connected ? AppTheme.primary : UIColor.systemGray
        pttButton.alpha = connected ? 1.0 : 0.55
    }

    func showLoginOrAlert() {
        let alert = UIAlertController(title: "Session Expired", message: "Please log in again.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            self.navigationController?.popToRootViewController(animated: true)
        })
        present(alert, animated: true)
    }
}
