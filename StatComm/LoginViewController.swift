import LocalAuthentication
import PhotosUI
import SafariServices
import UIKit

final class LoginViewController: UIViewController {
    private enum LegalDocument {
        static let terms = URL(string: "https://app.statcomm.net/terms-of-use.html")!
        static let privacy = URL(string: "https://app.statcomm.net/privacy-policy.html")!
    }

    private let gradientLayer = CAGradientLayer()
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let cardView = UIView()
    private let logoImageView = UIImageView(image: UIImage(named: "logo-sm"))
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let emailField = UITextField()
    private let passwordField = UITextField()
    private let loginButton = UIButton(type: .system)
    private let passkeyButton = UIButton(type: .system)
    private let addPasskeyButton = UIButton(type: .system)
    private let continueButton = UIButton(type: .system)
    private let biometricButton = UIButton(type: .system)
    private let registerButton = UIButton(type: .system)
    private let termsLinkButton = UIButton(type: .system)
    private let privacyLinkButton = UIButton(type: .system)
    private let errorLabel = UILabel()
    private var biometricContext = LAContext()
    private var passkeyCoordinator: PasskeyCoordinator?

    override func viewDidLoad() {
        super.viewDidLoad()
        configureNavigation()
        configureViews()
        configureLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        gradientLayer.frame = view.bounds
    }

    private func configureNavigation() {
        title = ""
        navigationController?.setNavigationBarHidden(true, animated: false)
    }

    private func configureViews() {
        AppTheme.applyContentBase(to: view)
        gradientLayer.colors = [
            UIColor(red: 0.255, green: 0.285, blue: 0.330, alpha: 1).cgColor,
            UIColor(red: 0.220, green: 0.250, blue: 0.295, alpha: 1).cgColor,
            UIColor(red: 0.190, green: 0.225, blue: 0.265, alpha: 1).cgColor
        ]
        gradientLayer.locations = [0, 0.72, 1]
        view.layer.insertSublayer(gradientLayer, at: 0)

        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentView.translatesAutoresizingMaskIntoConstraints = false

        cardView.backgroundColor = UIColor(red: 0.145, green: 0.168, blue: 0.208, alpha: 1)
        cardView.layer.cornerRadius = 18
        cardView.layer.borderWidth = 1
        cardView.layer.borderColor = UIColor.white.withAlphaComponent(0.10).cgColor
        cardView.layer.shadowColor = UIColor.black.cgColor
        cardView.layer.shadowOpacity = 0.16
        cardView.layer.shadowRadius = 24
        cardView.layer.shadowOffset = CGSize(width: 0, height: 14)
        cardView.translatesAutoresizingMaskIntoConstraints = false

        logoImageView.contentMode = .scaleAspectFit

        titleLabel.text = "Sign in to StatComm"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 24, weight: .black)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        subtitleLabel.text = "Welcome back"
        subtitleLabel.textColor = AppTheme.mutedText
        subtitleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        subtitleLabel.textAlignment = .center

        styleAuthField(emailField, placeholder: "Email Address", systemImage: "envelope")
        emailField.keyboardType = .emailAddress
        emailField.textContentType = .username

        styleAuthField(passwordField, placeholder: "Password", systemImage: "lock")
        passwordField.isSecureTextEntry = true
        passwordField.textContentType = .password

        AppTheme.stylePrimaryButton(loginButton, title: "Sign In")
        loginButton.addTarget(self, action: #selector(loginTapped), for: .touchUpInside)

        AppTheme.styleSecondaryButton(passkeyButton, title: "Sign In with Passkey")
        passkeyButton.addTarget(self, action: #selector(passkeyTapped), for: .touchUpInside)

        AppTheme.styleSecondaryButton(addPasskeyButton, title: "Add Passkey")
        addPasskeyButton.addTarget(self, action: #selector(addPasskeyTapped), for: .touchUpInside)
        addPasskeyButton.isHidden = true

        AppTheme.styleSecondaryButton(continueButton, title: "Continue Without Passkey")
        continueButton.addTarget(self, action: #selector(continueTapped), for: .touchUpInside)
        continueButton.isHidden = true

        AppTheme.styleSecondaryButton(biometricButton, title: "Sign In with Face ID")
        biometricButton.addTarget(self, action: #selector(biometricTapped), for: .touchUpInside)
        biometricButton.isHidden = true

        AppTheme.styleSecondaryButton(registerButton, title: "Create Account")
        registerButton.addTarget(self, action: #selector(registerTapped), for: .touchUpInside)

        styleLegalLink(termsLinkButton, title: "Terms of Use")
        termsLinkButton.addTarget(self, action: #selector(termsLinkTapped), for: .touchUpInside)

        styleLegalLink(privacyLinkButton, title: "Privacy Policy")
        privacyLinkButton.addTarget(self, action: #selector(privacyLinkTapped), for: .touchUpInside)

        errorLabel.textColor = UIColor(red: 1.00, green: 0.79, blue: 0.80, alpha: 1)
        errorLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true

        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(cardView)

        let formStack = UIStackView(arrangedSubviews: [
            emailField,
            passwordField,
            loginButton,
            passkeyButton,
            addPasskeyButton,
            continueButton,
            biometricButton,
            registerButton
        ])
        formStack.axis = .vertical
        formStack.spacing = 12

        let legalStack = UIStackView(arrangedSubviews: [
            termsLinkButton,
            privacyLinkButton
        ])
        legalStack.axis = .horizontal
        legalStack.alignment = .center
        legalStack.distribution = .fillEqually
        legalStack.spacing = 10

        let stack = UIStackView(arrangedSubviews: [
            logoImageView,
            titleLabel,
            subtitleLabel,
            errorLabel,
            formStack,
            legalStack
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor),

            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            cardView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor, constant: -34),
            cardView.topAnchor.constraint(greaterThanOrEqualTo: contentView.safeAreaLayoutGuide.topAnchor, constant: 24),
            cardView.bottomAnchor.constraint(lessThanOrEqualTo: contentView.safeAreaLayoutGuide.bottomAnchor, constant: -24),

            logoImageView.heightAnchor.constraint(equalToConstant: 92),
            emailField.heightAnchor.constraint(equalToConstant: 46),
            passwordField.heightAnchor.constraint(equalToConstant: 46),
            loginButton.heightAnchor.constraint(equalToConstant: 44),
            passkeyButton.heightAnchor.constraint(equalToConstant: 42),
            addPasskeyButton.heightAnchor.constraint(equalToConstant: 42),
            continueButton.heightAnchor.constraint(equalToConstant: 42),
            biometricButton.heightAnchor.constraint(equalToConstant: 42),
            registerButton.heightAnchor.constraint(equalToConstant: 42),
            termsLinkButton.heightAnchor.constraint(equalToConstant: 28),
            privacyLinkButton.heightAnchor.constraint(equalToConstant: 28),

            stack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -24)
        ])

        configureBiometricButton()
    }

    private func styleLegalLink(_ button: UIButton, title: String) {
        button.configuration = nil
        button.setTitle(title, for: .normal)
        button.setTitleColor(UIColor.white.withAlphaComponent(0.86), for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 12, weight: .bold)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.82
    }

    @objc private func loginTapped() {
        errorLabel.isHidden = true
        view.endEditing(true)

        guard let email = emailField.text, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let password = passwordField.text, !password.isEmpty else {
            showError("Please enter both email and password.")
            return
        }

        loginButton.isEnabled = false
        loginButton.setTitle("Signing In...", for: .normal)

        Task {
            do {
                _ = try await StatCommAPI.shared.login(email: email, password: password)
                await MainActor.run {
                    self.showHome()
                }
            } catch StatCommAPIError.httpError(let status, _) where status == 401 {
                await MainActor.run {
                    self.showError("Invalid credentials. Please try again.")
                    self.resetLoginButton()
                }
            } catch {
                await MainActor.run {
                    self.showError(authErrorMessage(from: error, fallback: "Unable to sign in. Please try again."))
                    self.resetLoginButton()
                }
            }
        }
    }

    @objc private func passkeyTapped() {
        errorLabel.isHidden = true
        view.endEditing(true)

        guard let email = emailField.text, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showError("Please enter your email address first.")
            return
        }

        passkeyButton.isEnabled = false
        passkeyButton.setTitle("Checking Passkey...", for: .normal)

        Task {
            do {
                let options = try await StatCommAPI.shared.beginPasskeyAuthentication(email: email)
                let coordinator = await MainActor.run { PasskeyCoordinator(presentationAnchorView: self.view) }
                await MainActor.run { self.passkeyCoordinator = coordinator }
                guard let credential = try await coordinator.perform(.authentication(options)) as? PasskeyAuthenticationResponse else {
                    throw StatCommAPIError.invalidResponse
                }
                _ = try await StatCommAPI.shared.finishPasskeyAuthentication(credential)
                await MainActor.run {
                    self.showHome()
                }
            } catch {
                await MainActor.run {
                    self.showError(authErrorMessage(from: error, fallback: "Unable to sign in with passkey."))
                    self.resetPasskeyButton()
                }
            }
        }
    }

    @objc private func addPasskeyTapped() {
        addPasskeyButton.isEnabled = false
        addPasskeyButton.setTitle("Adding Passkey...", for: .normal)

        Task {
            do {
                let options = try await StatCommAPI.shared.beginPasskeyRegistration()
                let coordinator = await MainActor.run { PasskeyCoordinator(presentationAnchorView: self.view) }
                await MainActor.run { self.passkeyCoordinator = coordinator }
                guard let credential = try await coordinator.perform(.registration(options, name: UIDevice.current.name)) as? PasskeyRegistrationResponse else {
                    throw StatCommAPIError.invalidResponse
                }
                try await StatCommAPI.shared.finishPasskeyRegistration(credential)
                await MainActor.run {
                    self.showHome()
                }
            } catch {
                await MainActor.run {
                    self.showError(authErrorMessage(from: error, fallback: "Unable to add passkey."))
                    self.addPasskeyButton.isEnabled = true
                    self.addPasskeyButton.setTitle("Add Passkey", for: .normal)
                }
            }
        }
    }

    @objc private func continueTapped() {
        showHome()
    }

    @objc private func registerTapped() {
        let registerViewController = RegisterViewController()
        registerViewController.onRegistrationComplete = { [weak self] email, message in
            self?.emailField.text = email
            self?.showNotice(message)
        }

        let navigationController = UINavigationController(rootViewController: registerViewController)
        if let sheet = navigationController.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
        }
        present(navigationController, animated: true)
    }

    @objc private func termsLinkTapped() {
        presentLegalDocument(LegalDocument.terms)
    }

    @objc private func privacyLinkTapped() {
        presentLegalDocument(LegalDocument.privacy)
    }

    private func presentLegalDocument(_ url: URL) {
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = AppTheme.primary
        present(safari, animated: true)
    }

    @objc private func biometricTapped() {
        errorLabel.isHidden = true
        view.endEditing(true)

        let context = LAContext()
        context.localizedCancelTitle = "Use Password"

        var error: NSError?
        guard SecureStore.loginToken != nil,
              context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            showError("Face ID is not available. Please sign in with your password.")
            configureBiometricButton()
            return
        }

        biometricButton.isEnabled = false
        biometricButton.setTitle("Checking...", for: .normal)

        context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: "Use Face ID to unlock StatComm."
        ) { [weak self] success, _ in
            Task { @MainActor in
                guard let self else { return }

                if success {
                    await self.openSavedSessionAfterBiometric()
                } else {
                    self.showError("Face ID was canceled. You can still sign in with your password.")
                    self.resetBiometricButton()
                }
            }
        }
    }

    private func resetLoginButton() {
        loginButton.isEnabled = true
        loginButton.setTitle("Sign In", for: .normal)
    }

    private func resetBiometricButton() {
        biometricButton.isEnabled = true
        configureBiometricButton()
    }

    private func resetPasskeyButton() {
        passkeyButton.isEnabled = true
        passkeyButton.setTitle("Sign In with Passkey", for: .normal)
    }

    private func configureBiometricButton() {
        biometricContext = LAContext()
        var error: NSError?
        let hasToken = SecureStore.loginToken != nil
        let canUseBiometrics = biometricContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        biometricButton.isHidden = !hasToken || !canUseBiometrics

        guard hasToken, canUseBiometrics else { return }

        let title: String
        switch biometricContext.biometryType {
        case .faceID:
            title = "Sign In with Face ID"
        case .touchID:
            title = "Sign In with Touch ID"
        default:
            title = "Sign In with Biometrics"
        }

        biometricButton.setTitle(title, for: .normal)
    }

    private func openSavedSessionAfterBiometric() async {
        if await StatCommAPI.shared.validateToken() {
            showHome()
        } else {
            SecureStore.clearSession()
            showError("Your saved session has expired. Please sign in with your password.")
            resetBiometricButton()
        }
    }

    private func showAddPasskeyOffer() {
        if #available(iOS 16.0, *) {
            showNotice("Signed in. Add a passkey for faster sign-in next time.")
            loginButton.isHidden = true
            passkeyButton.isHidden = true
            biometricButton.isHidden = true
            registerButton.isHidden = true
            addPasskeyButton.isHidden = false
            continueButton.isHidden = false
            addPasskeyButton.isEnabled = true
            addPasskeyButton.setTitle("Add Passkey", for: .normal)
        } else {
            showHome()
        }
    }

    private func showHome() {
        AppSessionRouter.routeAuthenticatedSession(from: view.window)
    }

    private func showError(_ message: String) {
        errorLabel.textColor = UIColor(red: 1.00, green: 0.79, blue: 0.80, alpha: 1)
        errorLabel.text = message
        errorLabel.isHidden = false
    }

    private func showNotice(_ message: String) {
        errorLabel.textColor = UIColor(red: 0.75, green: 0.96, blue: 0.86, alpha: 1)
        errorLabel.text = message
        errorLabel.isHidden = false
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}

final class RegisterViewController: UIViewController {
    var onRegistrationComplete: ((String, String) -> Void)?

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let logoImageView = UIImageView(image: UIImage(named: "logo-sm"))
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let emailField = UITextField()
    private let passwordField = UITextField()
    private let confirmationField = UITextField()
    private let avatarPreview = UIImageView()
    private let avatarButton = UIButton(type: .system)
    private let termsButton = UIButton(type: .system)
    private let registerButton = UIButton(type: .system)
    private let errorLabel = UILabel()
    private var selectedAvatarData: Data?
    private var hasAcceptedTerms = false {
        didSet { updateTermsButton() }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
    }

    private func configureNavigation() {
        title = nil
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationController?.navigationBar.tintColor = AppTheme.primary

        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.contentBackground
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.08)
        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
    }

    private func configureViews() {
        scrollView.keyboardDismissMode = .interactive
        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        logoImageView.contentMode = .scaleAspectFit

        titleLabel.text = "Create account"
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 24, weight: .black)
        titleLabel.textAlignment = .center

        subtitleLabel.text = "Registration requires an invitation."
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0

        styleAuthField(emailField, placeholder: "Email Address", systemImage: "envelope", lightMode: true)
        emailField.keyboardType = .emailAddress
        emailField.textContentType = .username

        styleAuthField(passwordField, placeholder: "Password", systemImage: "lock", lightMode: true)
        passwordField.isSecureTextEntry = true
        passwordField.textContentType = .newPassword

        styleAuthField(confirmationField, placeholder: "Confirm Password", systemImage: "lock.rotation", lightMode: true)
        confirmationField.isSecureTextEntry = true
        confirmationField.textContentType = .newPassword

        avatarPreview.image = UIImage(systemName: "person.crop.circle.fill")
        avatarPreview.tintColor = AppTheme.primary
        avatarPreview.contentMode = .scaleAspectFill
        avatarPreview.backgroundColor = UIColor(red: 0.90, green: 0.96, blue: 0.95, alpha: 1)
        avatarPreview.layer.cornerRadius = 36
        avatarPreview.layer.masksToBounds = true

        avatarButton.configuration = nil
        avatarButton.setTitle("Choose Avatar", for: .normal)
        avatarButton.setTitleColor(AppTheme.primary, for: .normal)
        avatarButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .bold)
        avatarButton.addTarget(self, action: #selector(avatarTapped), for: .touchUpInside)

        termsButton.configuration = nil
        termsButton.contentHorizontalAlignment = .leading
        termsButton.setTitleColor(AppTheme.darkText, for: .normal)
        termsButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        termsButton.titleLabel?.numberOfLines = 0
        termsButton.addTarget(self, action: #selector(termsTapped), for: .touchUpInside)
        updateTermsButton()

        AppTheme.stylePrimaryButton(registerButton, title: "Register")
        registerButton.addTarget(self, action: #selector(registerTapped), for: .touchUpInside)

        errorLabel.textColor = AppTheme.danger
        errorLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true

        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        let avatarStack = UIStackView(arrangedSubviews: [avatarPreview, avatarButton])
        avatarStack.axis = .vertical
        avatarStack.alignment = .center
        avatarStack.spacing = 8

        [emailField, passwordField, confirmationField, registerButton].forEach {
            $0.heightAnchor.constraint(equalToConstant: 46).isActive = true
        }
        avatarPreview.widthAnchor.constraint(equalToConstant: 72).isActive = true
        avatarPreview.heightAnchor.constraint(equalToConstant: 72).isActive = true

        [
            logoImageView,
            titleLabel,
            subtitleLabel,
            errorLabel,
            emailField,
            passwordField,
            confirmationField,
            avatarStack,
            termsButton,
            registerButton
        ].forEach { contentStack.addArrangedSubview($0) }

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -24),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 18),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -48),
            logoImageView.heightAnchor.constraint(equalToConstant: 78)
        ])
    }

    @objc private func avatarTapped() {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func termsTapped() {
        hasAcceptedTerms.toggle()
    }

    @objc private func registerTapped() {
        view.endEditing(true)
        errorLabel.isHidden = true

        let email = emailField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let password = passwordField.text ?? ""
        let confirmation = confirmationField.text ?? ""

        guard !email.isEmpty, !password.isEmpty, !confirmation.isEmpty else {
            showError("Please complete all required fields.")
            return
        }

        guard password == confirmation else {
            showError("Passwords do not match.")
            return
        }

        guard password.count >= 6 else {
            showError("Password must be at least 6 characters.")
            return
        }

        guard hasAcceptedTerms else {
            showError("Please accept the terms of service.")
            return
        }

        registerButton.isEnabled = false
        registerButton.setTitle("Registering...", for: .normal)

        Task {
            do {
                let response = try await StatCommAPI.shared.register(
                    email: email,
                    password: password,
                    passwordConfirmation: confirmation,
                    avatarData: selectedAvatarData
                )
                await MainActor.run {
                    self.onRegistrationComplete?(email.lowercased(), response.message)
                    self.dismiss(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.showError(authErrorMessage(from: error, fallback: "Unable to register. Please try again."))
                    self.resetRegisterButton()
                }
            }
        }
    }

    private func updateTermsButton() {
        let imageName = hasAcceptedTerms ? "checkmark.square.fill" : "square"
        termsButton.setImage(UIImage(systemName: imageName), for: .normal)
        termsButton.tintColor = hasAcceptedTerms ? AppTheme.primary : AppTheme.secondaryText
        termsButton.setTitle("  I accept the terms of service.", for: .normal)
    }

    private func resetRegisterButton() {
        registerButton.isEnabled = true
        registerButton.setTitle("Register", for: .normal)
    }

    private func showError(_ message: String) {
        errorLabel.text = message
        errorLabel.isHidden = false
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}

extension RegisterViewController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)

        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else {
            return
        }

        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            guard let image = object as? UIImage else { return }
            let resized = image.scaledForAvatarUpload()
            let data = resized.jpegData(compressionQuality: 0.82)

            DispatchQueue.main.async {
                self?.avatarPreview.image = resized
                self?.selectedAvatarData = data
            }
        }
    }
}

private func styleAuthField(_ textField: UITextField, placeholder: String, systemImage: String, lightMode: Bool = false) {
    textField.backgroundColor = lightMode ? .white : UIColor.white.withAlphaComponent(0.94)
    textField.textColor = AppTheme.darkText
    textField.tintColor = AppTheme.primary
    textField.font = .systemFont(ofSize: 15, weight: .semibold)
    textField.layer.cornerRadius = 10
    textField.layer.masksToBounds = true
    textField.layer.borderWidth = 1
    textField.layer.borderColor = UIColor.black.withAlphaComponent(lightMode ? 0.08 : 0).cgColor
    textField.clearButtonMode = .whileEditing
    textField.autocapitalizationType = .none
    textField.autocorrectionType = .no
    textField.attributedPlaceholder = NSAttributedString(
        string: placeholder,
        attributes: [.foregroundColor: UIColor.systemGray]
    )

    let imageView = UIImageView(image: UIImage(systemName: systemImage))
    imageView.tintColor = AppTheme.primary
    imageView.contentMode = .scaleAspectFit

    let container = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 44))
    imageView.frame = CGRect(x: 13, y: 12, width: 18, height: 20)
    container.addSubview(imageView)
    textField.leftView = container
    textField.leftViewMode = .always
}

private func authErrorMessage(from error: Error, fallback: String) -> String {
    guard case StatCommAPIError.httpError(_, let message) = error,
          let data = message.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return fallback
    }

    if let error = json["error"] as? String {
        return error
    }

    if let message = json["message"] as? String {
        return message
    }

    if let errors = json["errors"] as? [String: Any] {
        for value in errors.values {
            if let messages = value as? [String], let first = messages.first {
                return first
            }
            if let message = value as? String {
                return message
            }
        }
    }

    return fallback
}

private extension UIImage {
    func scaledForAvatarUpload(maxDimension: CGFloat = 900) -> UIImage {
        let longestSide = max(size.width, size.height)
        guard longestSide > maxDimension else { return self }

        let scale = maxDimension / longestSide
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
