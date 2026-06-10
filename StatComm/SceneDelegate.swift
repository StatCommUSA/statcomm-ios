import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.tintColor = AppTheme.primary
        window.rootViewController = SplashViewController { [weak self] in
            self?.makeRootViewController() ?? UINavigationController(rootViewController: LoginViewController())
        }
        window.makeKeyAndVisible()
        self.window = window
        AppHeartbeatCoordinator.shared.start()
    }

    private func makeRootViewController() -> UIViewController {
        if SecureStore.loginToken != nil {
            return SessionBootstrapViewController()
        }

        return UINavigationController(rootViewController: LoginViewController())
    }

    func sceneWillResignActive(_ scene: UIScene) {
        if RadioService.shared.isTransmitting {
            RadioService.shared.pttRelease()
        }
        AppHeartbeatCoordinator.shared.stop()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AppHeartbeatCoordinator.shared.start()
    }
}

private final class SplashViewController: UIViewController {
    private let markContainer = UIView()
    private let redTop = UIView()
    private let redLeft = UIView()
    private let blueRight = UIView()
    private let blueBottom = UIView()
    private let wordmarkLabel = UILabel()
    private let makeNextViewController: () -> UIViewController

    init(makeNextViewController: @escaping () -> UIViewController) {
        self.makeNextViewController = makeNextViewController
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppTheme.logoBackground
        configureViews()
        configureLayout()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playAnimation()
    }

    private func configureViews() {
        [markContainer, redTop, redLeft, blueRight, blueBottom, wordmarkLabel].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        let red = UIColor(red: 1.0, green: 0.31, blue: 0.32, alpha: 1)
        let cyan = UIColor(red: 0.0, green: 0.66, blue: 0.76, alpha: 1)

        [redTop, redLeft].forEach {
            $0.backgroundColor = red
            $0.layer.cornerRadius = 7
            $0.alpha = 0
        }

        [blueRight, blueBottom].forEach {
            $0.backgroundColor = cyan
            $0.layer.cornerRadius = 7
            $0.alpha = 0
        }

        let text = NSMutableAttributedString(
            string: "STAT",
            attributes: [
                .foregroundColor: red,
                .font: UIFont.systemFont(ofSize: 30, weight: .black)
            ]
        )
        text.append(NSAttributedString(
            string: "COMM",
            attributes: [
                .foregroundColor: cyan,
                .font: UIFont.systemFont(ofSize: 30, weight: .black)
            ]
        ))
        wordmarkLabel.attributedText = text
        wordmarkLabel.alpha = 0
        wordmarkLabel.textAlignment = .center

        markContainer.addSubview(redTop)
        markContainer.addSubview(redLeft)
        markContainer.addSubview(blueRight)
        markContainer.addSubview(blueBottom)
        view.addSubview(markContainer)
        view.addSubview(wordmarkLabel)
    }

    private func configureLayout() {
        NSLayoutConstraint.activate([
            markContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            markContainer.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -22),
            markContainer.widthAnchor.constraint(equalToConstant: 82),
            markContainer.heightAnchor.constraint(equalToConstant: 82),

            redTop.centerXAnchor.constraint(equalTo: markContainer.centerXAnchor),
            redTop.topAnchor.constraint(equalTo: markContainer.topAnchor),
            redTop.widthAnchor.constraint(equalToConstant: 26),
            redTop.heightAnchor.constraint(equalToConstant: 55),

            redLeft.leadingAnchor.constraint(equalTo: markContainer.leadingAnchor),
            redLeft.centerYAnchor.constraint(equalTo: markContainer.centerYAnchor),
            redLeft.widthAnchor.constraint(equalToConstant: 55),
            redLeft.heightAnchor.constraint(equalToConstant: 26),

            blueRight.trailingAnchor.constraint(equalTo: markContainer.trailingAnchor),
            blueRight.centerYAnchor.constraint(equalTo: markContainer.centerYAnchor),
            blueRight.widthAnchor.constraint(equalToConstant: 55),
            blueRight.heightAnchor.constraint(equalToConstant: 26),

            blueBottom.centerXAnchor.constraint(equalTo: markContainer.centerXAnchor),
            blueBottom.bottomAnchor.constraint(equalTo: markContainer.bottomAnchor),
            blueBottom.widthAnchor.constraint(equalToConstant: 26),
            blueBottom.heightAnchor.constraint(equalToConstant: 55),

            wordmarkLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            wordmarkLabel.topAnchor.constraint(equalTo: markContainer.bottomAnchor, constant: 18),
            wordmarkLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            wordmarkLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func playAnimation() {
        guard !UIAccessibility.isReduceMotionEnabled else {
            finish()
            return
        }

        let leftOffset = -view.bounds.width
        let rightOffset = view.bounds.width
        redTop.transform = CGAffineTransform(translationX: leftOffset, y: 0)
        redLeft.transform = CGAffineTransform(translationX: leftOffset, y: 0)
        blueRight.transform = CGAffineTransform(translationX: rightOffset, y: 0)
        blueBottom.transform = CGAffineTransform(translationX: rightOffset, y: 0)
        wordmarkLabel.transform = CGAffineTransform(translationX: 0, y: view.bounds.height * 0.42)

        UIView.animate(
            withDuration: 0.62,
            delay: 0.08,
            usingSpringWithDamping: 0.82,
            initialSpringVelocity: 0.65,
            options: [.curveEaseOut],
            animations: {
                [self.redTop, self.redLeft, self.blueRight, self.blueBottom].forEach {
                    $0.alpha = 1
                    $0.transform = .identity
                }
            },
            completion: { [weak self] _ in
                self?.animateWordmark()
            }
        )
    }

    private func animateWordmark() {
        UIView.animate(
            withDuration: 0.46,
            delay: 0.02,
            usingSpringWithDamping: 0.88,
            initialSpringVelocity: 0.55,
            options: [.curveEaseOut],
            animations: {
                self.wordmarkLabel.alpha = 1
                self.wordmarkLabel.transform = .identity
            },
            completion: { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                    self?.finish()
                }
            }
        )
    }

    private func finish() {
        guard let window = view.window else { return }
        let next = makeNextViewController()
        UIView.transition(with: window, duration: 0.22, options: [.transitionCrossDissolve]) {
            window.rootViewController = next
        }
    }
}

private final class SessionBootstrapViewController: UIViewController {
    private let activityIndicator = UIActivityIndicatorView(style: .large)
    private let messageLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyContentBase(to: view)
        configureViews()
        validateSavedSession()
    }

    private func configureViews() {
        activityIndicator.color = AppTheme.primary
        activityIndicator.startAnimating()
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.text = "Checking your session..."
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textAlignment = .center
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(activityIndicator)
        view.addSubview(messageLabel)

        NSLayoutConstraint.activate([
            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -16),

            messageLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            messageLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            messageLabel.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 18)
        ])
    }

    private func validateSavedSession() {
        Task { [weak self] in
            let isReady = await self?.savedSessionIsReady() == true

            await MainActor.run {
                if isReady {
                    self?.showMainApp()
                } else {
                    self?.clearAndShowLogin()
                }
            }
        }
    }

    private func savedSessionIsReady() async -> Bool {
        guard SecureStore.loginToken != nil else { return false }

        guard await StatCommAPI.shared.validateToken() else {
            return false
        }

        if UserDefaults.standard.bool(forKey: "userNeedsProfileCompletion") {
            return true
        }

        do {
            _ = try await StatCommAPI.shared.fetchDashboard()
            return true
        } catch {
            AppDiagnostics.warning("Saved session failed startup data check", context: [
                "screen": "startup",
                "action": "session_bootstrap"
            ])
            return false
        }
    }

    private func showMainApp() {
        AppSessionRouter.routeAuthenticatedSession(from: view.window)
    }

    private func clearAndShowLogin() {
        SecureStore.clearSession()
        view.window?.rootViewController = UINavigationController(rootViewController: LoginViewController())
    }
}
