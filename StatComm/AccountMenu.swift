import PhotosUI
import UIKit

extension Notification.Name {
    static let accountProfileDidUpdate = Notification.Name("AccountProfileDidUpdate")
}

private final class HeaderLogoMarkView: UIView {
    private let red = UIColor(red: 1.0, green: 0.31, blue: 0.32, alpha: 1)
    private let cyan = UIColor(red: 0.0, green: 0.66, blue: 0.76, alpha: 1)

    override func draw(_ rect: CGRect) {
        super.draw(rect)

        let inset = rect.width * 0.08
        let size = min(rect.width, rect.height) - inset * 2
        let origin = CGPoint(
            x: rect.midX - size / 2,
            y: rect.midY - size / 2
        )
        let thickness = size * 0.34
        let arm = (size - thickness) / 2
        let radius = thickness * 0.22
        let centerX = origin.x + arm
        let centerY = origin.y + arm

        fillRounded(CGRect(x: centerX, y: origin.y, width: thickness, height: arm + thickness), color: red, radius: radius)
        fillRounded(CGRect(x: origin.x, y: centerY, width: arm + thickness, height: thickness), color: red, radius: radius)
        fillRounded(CGRect(x: centerX + thickness / 2, y: centerY, width: arm + thickness / 2, height: thickness), color: cyan, radius: radius)
        fillRounded(CGRect(x: centerX, y: centerY + thickness / 2, width: thickness, height: arm + thickness / 2), color: cyan, radius: radius)
    }

    private func fillRounded(_ rect: CGRect, color: UIColor, radius: CGFloat) {
        color.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
    }
}

enum AccountMenu {
    private static let logoViewTag = 481_242

    static func install(on viewController: UIViewController) {
        let button = makeButton(for: viewController)
        viewController.navigationItem.leftBarButtonItem = nil
        viewController.navigationItem.rightBarButtonItem = UIBarButtonItem(customView: button)
        viewController.navigationItem.titleView = makeLogoTitleView()
        removeLegacyLogo(from: viewController)
    }

    private static func makeLogoTitleView() -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        container.isUserInteractionEnabled = false
        container.translatesAutoresizingMaskIntoConstraints = false

        let iconView = HeaderLogoMarkView()
        iconView.backgroundColor = .clear
        iconView.isOpaque = false
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let wordmarkLabel = UILabel()
        let wordmark = NSMutableAttributedString(
            string: "STAT",
            attributes: [
                .foregroundColor: UIColor(red: 1.0, green: 0.31, blue: 0.32, alpha: 1),
                .font: UIFont.systemFont(ofSize: 22, weight: .heavy),
                .kern: 1.2
            ]
        )
        wordmark.append(NSAttributedString(
            string: "COMM",
            attributes: [
                .foregroundColor: UIColor(red: 0.0, green: 0.66, blue: 0.76, alpha: 1),
                .font: UIFont.systemFont(ofSize: 22, weight: .heavy),
                .kern: 1.2
            ]
        ))
        wordmarkLabel.attributedText = wordmark
        wordmarkLabel.adjustsFontSizeToFitWidth = true
        wordmarkLabel.minimumScaleFactor = 0.86
        wordmarkLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [iconView, wordmarkLabel])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: 188),
            container.heightAnchor.constraint(equalToConstant: 40),
            iconView.widthAnchor.constraint(equalToConstant: 30),
            iconView.heightAnchor.constraint(equalToConstant: 30),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])

        return container
    }

    private static func removeLegacyLogo(from viewController: UIViewController) {
        guard let navigationBar = viewController.navigationController?.navigationBar else { return }
        navigationBar.viewWithTag(logoViewTag)?.removeFromSuperview()
    }

    static func makeButton(for viewController: UIViewController) -> UIButton {
        let button = AccountAvatarButton()
        button.configureFromStoredUser()
        button.menu = makeMenu(for: viewController)
        button.showsMenuAsPrimaryAction = true
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 36),
            button.heightAnchor.constraint(equalToConstant: 34)
        ])
        return button
    }

    private static func makeMenu(for viewController: UIViewController) -> UIMenu {
        var actions: [UIMenuElement] = []

        if isEMSUser {
            actions.append(UIAction(title: "Change Unit", image: UIImage(systemName: "pencil")) { [weak viewController] _ in
                guard let viewController else { return }
                showUnitSelection(from: viewController, required: false)
            })
        }

        let profile = UIAction(title: "Profile", image: UIImage(systemName: "person.crop.circle")) { [weak viewController] _ in
            guard let viewController else { return }
            showProfile(from: viewController)
        }
        actions.append(profile)

        let settings = UIAction(title: "Settings", image: UIImage(systemName: "gearshape")) { [weak viewController] _ in
            guard let viewController else { return }
            showSettings(from: viewController)
        }
        actions.append(settings)

        let logoutAction = UIAction(title: "Logout", image: UIImage(systemName: "rectangle.portrait.and.arrow.right"), attributes: .destructive) { [weak viewController] _ in
            guard let viewController else { return }
            logout(from: viewController)
        }
        actions.append(logoutAction)

        return UIMenu(title: "", children: actions)
    }

    static var isEMSUser: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")
        return role == "Paramedic" || role == "Paramedic Administrator"
    }

    static var needsUnitSelection: Bool {
        isEMSUser && (
            UserDefaults.standard.object(forKey: "userAttachedUnitId") == nil ||
            UserDefaults.standard.integer(forKey: "userAttachedUnitId") <= 0
        )
    }

    static func showUnitSelection(from viewController: UIViewController, required: Bool) {
        let unitSelection = UnitSelectionViewController()
        unitSelection.isRequired = required
        let navigationController = UINavigationController(rootViewController: unitSelection)
        navigationController.isModalInPresentation = required
        viewController.present(navigationController, animated: true)
    }

    private static func showProfile(from viewController: UIViewController) {
        let profileViewController = ProfileViewController()
        if let navigationController = viewController.navigationController {
            navigationController.pushViewController(profileViewController, animated: true)
            return
        }

        viewController.present(UINavigationController(rootViewController: profileViewController), animated: true)
    }

    private static func showSettings(from viewController: UIViewController) {
        let settingsViewController = SettingsViewController()
        if let navigationController = viewController.navigationController {
            navigationController.pushViewController(settingsViewController, animated: true)
            return
        }

        viewController.present(UINavigationController(rootViewController: settingsViewController), animated: true)
    }

    private static func logout(from viewController: UIViewController) {
        Task { @MainActor in
            EMSLocationUpdateManager.shared.updateActivePatientState(false)
        }
        AppHeartbeatCoordinator.shared.stop()
        Task {
            await RadioService.shared.disconnect()
        }
        SecureStore.clearSession()
        let login = UINavigationController(rootViewController: LoginViewController())
        viewController.view.window?.rootViewController = login
        viewController.view.window?.makeKeyAndVisible()
    }
}

final class AccountAvatarButton: UIButton {
    private var imageTask: URLSessionDataTask?
    private var isObservingProfileUpdates = false

    deinit {
        imageTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    func configureFromStoredUser() {
        if !isObservingProfileUpdates {
            NotificationCenter.default.addObserver(self, selector: #selector(profileDidUpdate), name: .accountProfileDidUpdate, object: nil)
            isObservingProfileUpdates = true
        }

        imageTask?.cancel()
        configuration = nil
        backgroundColor = AppTheme.primary
        layer.cornerRadius = 17
        layer.masksToBounds = true
        layer.borderWidth = 2
        layer.borderColor = UIColor.white.cgColor
        titleLabel?.font = .systemFont(ofSize: 12, weight: .black)
        setTitleColor(.white, for: .normal)
        setTitle(Self.initials, for: .normal)
        setImage(nil, for: .normal)
        accessibilityLabel = "Account menu"
        imageView?.contentMode = .scaleAspectFill

        guard
            let avatarURLString = UserDefaults.standard.string(forKey: "userAvatarUrl"),
            let avatarURL = URL(string: avatarURLString),
            avatarURL.scheme?.hasPrefix("http") == true
        else { return }

        imageTask = URLSession.shared.dataTask(with: avatarURL) { [weak self] data, _, _ in
            guard
                let self,
                let data,
                let image = UIImage(data: data)
            else { return }

            DispatchQueue.main.async {
                self.setTitle(nil, for: .normal)
                self.setImage(image, for: .normal)
                self.imageView?.contentMode = .scaleAspectFill
            }
        }
        imageTask?.resume()
    }

    @objc private func profileDidUpdate() {
        configureFromStoredUser()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView?.frame = bounds
    }

    private static var initials: String {
        let defaults = UserDefaults.standard
        let first = defaults.string(forKey: "userFirstName")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let last = defaults.string(forKey: "userLastName")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let initials = [first, last]
            .compactMap { $0.first }
            .map { String($0).uppercased() }
            .joined()

        if !initials.isEmpty {
            return String(initials.prefix(2))
        }

        let email = defaults.string(forKey: "userEmail")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return email.first.map { String($0).uppercased() } ?? "SC"
    }
}

final class ProfileViewController: UIViewController {
    var isRequiredCompletion = false
    var onProfileCompleted: (() -> Void)?

    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let stackView = UIStackView()
    private let avatarImageView = UIImageView()
    private let avatarButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let saveButton = UIButton(type: .system)
    private let firstNameField = UITextField()
    private let lastNameField = UITextField()
    private let phoneField = UITextField()
    private let addressField = UITextField()
    private let address2Field = UITextField()
    private let cityField = UITextField()
    private let zipField = UITextField()
    private let stateButton = UIButton(type: .system)
    private let countyButton = UIButton(type: .system)
    private var selectedAvatarData: Data?
    private var profileOptions: ProfileOptionsResponse?
    private var selectedState: ProfileState?
    private var selectedCounty: ProfileCounty?
    private var requiresRegistrationCompletion = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nil
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
        loadProfile()
    }

    private func configureNavigation() {
        navigationItem.largeTitleDisplayMode = .never

        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.logoBackground
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.08)

        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.compactAppearance = appearance
        navigationController?.navigationBar.tintColor = AppTheme.primary

        if isRequiredCompletion {
            navigationItem.hidesBackButton = true
        }
    }

    private func configureViews() {
        scrollView.keyboardDismissMode = .interactive
        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        contentView.translatesAutoresizingMaskIntoConstraints = false

        stackView.axis = .vertical
        stackView.spacing = 12
        stackView.translatesAutoresizingMaskIntoConstraints = false

        avatarImageView.image = UIImage(systemName: "person.crop.circle.fill")
        avatarImageView.tintColor = AppTheme.primary
        avatarImageView.backgroundColor = UIColor(red: 0.90, green: 0.96, blue: 0.95, alpha: 1)
        avatarImageView.contentMode = .scaleAspectFill
        avatarImageView.layer.cornerRadius = 34
        avatarImageView.layer.masksToBounds = true

        avatarButton.configuration = nil
        avatarButton.setTitle("Change Avatar", for: .normal)
        avatarButton.setTitleColor(AppTheme.primary, for: .normal)
        avatarButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        avatarButton.addTarget(self, action: #selector(avatarTapped), for: .touchUpInside)

        [firstNameField, lastNameField, phoneField, addressField, address2Field, cityField, zipField].forEach(styleField)
        firstNameField.placeholder = "First Name"
        firstNameField.textContentType = .givenName
        lastNameField.placeholder = "Last Name"
        lastNameField.textContentType = .familyName
        phoneField.placeholder = "(205) 555-1234"
        phoneField.keyboardType = .phonePad
        phoneField.textContentType = .telephoneNumber
        phoneField.delegate = self
        addressField.placeholder = "Address"
        addressField.textContentType = .streetAddressLine1
        address2Field.placeholder = "Address 2"
        address2Field.textContentType = .streetAddressLine2
        cityField.placeholder = "City"
        cityField.textContentType = .addressCity
        zipField.placeholder = "ZIP Code"
        zipField.keyboardType = .numbersAndPunctuation
        zipField.textContentType = .postalCode

        [stateButton, countyButton].forEach(stylePickerButton)
        stateButton.setTitle("Select a state...", for: .normal)
        countyButton.setTitle("Select a county...", for: .normal)
        stateButton.addTarget(self, action: #selector(stateTapped), for: .touchUpInside)
        countyButton.addTarget(self, action: #selector(countyTapped), for: .touchUpInside)

        statusLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        AppTheme.stylePrimaryButton(saveButton, title: isRequiredCompletion ? "Complete Registration" : "Save Profile")
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)

        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(stackView)

        [firstNameField, lastNameField, phoneField, addressField, address2Field, cityField, zipField, stateButton, countyButton, saveButton].forEach {
            $0.heightAnchor.constraint(equalToConstant: 46).isActive = true
        }
        avatarImageView.widthAnchor.constraint(equalToConstant: 68).isActive = true
        avatarImageView.heightAnchor.constraint(equalToConstant: 68).isActive = true

        stackView.addArrangedSubview(makeLoadingCard())
        stackView.addArrangedSubview(statusLabel)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            stackView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24)
        ])
    }

    private func loadProfile() {
        setSaving(false, title: "Loading...")
        Task { [weak self] in
            guard let self else { return }
            do {
                let options = try await self.fetchProfileOptionsForCurrentMode()
                await MainActor.run {
                    self.profileOptions = options
                    self.requiresRegistrationCompletion = self.isRequiredCompletion || !options.user.firstLogin
                    self.selectedState = options.states.first { $0.id == options.selectedStateId }
                    self.selectedCounty = options.counties.first { $0.name == options.selectedCountyName }
                    self.apply(options)
                    self.renderForm(options)
                    self.setSaving(false)
                }
            } catch {
                AppDiagnostics.error("Profile options load failed", error: error, context: [
                    "screen": "profile",
                    "action": "load"
                ])
                await MainActor.run {
                    self.setSaving(false)
                    self.showStatus(Self.profileLoadMessage(for: error), isError: true)
                }
            }
        }
    }

    private func fetchProfileOptionsForCurrentMode(stateId: Int? = nil) async throws -> ProfileOptionsResponse {
        do {
            return try await StatCommAPI.shared.fetchProfileOptions(stateId: stateId, completion: isRequiredCompletion)
        } catch StatCommAPIError.httpError(let status, _) where isRequiredCompletion && (status == 404 || status == 405 || status == 428) {
            return try await StatCommAPI.shared.fetchProfileOptions(stateId: stateId)
        }
    }

    private static func profileLoadMessage(for error: Error) -> String {
        if case StatCommAPIError.httpError(let status, _) = error {
            if status == 401 {
                return "Please sign in again to complete your profile."
            }
            return "Unable to load your profile. Server returned \(status)."
        }

        return "Unable to load your profile."
    }

    private func apply(_ options: ProfileOptionsResponse) {
        let user = options.user
        firstNameField.text = user.firstName ?? ""
        lastNameField.text = user.lastName ?? ""
        phoneField.text = user.cellphone ?? ""
        addressField.text = user.addressA ?? ""
        address2Field.text = user.addressB ?? ""
        cityField.text = user.city ?? ""
        zipField.text = user.zip ?? ""
        stateButton.setTitle(selectedState?.name ?? "Select a state...", for: .normal)
        countyButton.setTitle(selectedCounty?.name ?? "Select a county...", for: .normal)
        loadAvatar(from: user.avatarUrl)
    }

    private func renderForm(_ options: ProfileOptionsResponse) {
        stackView.arrangedSubviews.forEach {
            stackView.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        stackView.addArrangedSubview(makeProfileHeader(options))
        stackView.addArrangedSubview(makeReadOnlySection(options.readonly))
        if requiresRegistrationCompletion {
            stackView.addArrangedSubview(makeCompletionIntroSection())
        }
        stackView.addArrangedSubview(makeEditableSection())
        stackView.addArrangedSubview(statusLabel)
        stackView.addArrangedSubview(saveButton)
    }

    private func makeLoadingCard() -> UIView {
        let label = UILabel()
        label.text = "Loading profile..."
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        return wrapProfileCard(label)
    }

    private func makeProfileHeader(_ options: ProfileOptionsResponse) -> UIView {
        let nameLabel = UILabel()
        nameLabel.text = options.readonly.name.isEmpty ? "Unnamed User" : options.readonly.name
        nameLabel.textColor = AppTheme.darkText
        nameLabel.font = .systemFont(ofSize: 17, weight: .black)

        let roleLabel = UILabel()
        roleLabel.text = options.readonly.role
        roleLabel.textColor = AppTheme.secondaryText
        roleLabel.font = .systemFont(ofSize: 12, weight: .bold)

        let textStack = UIStackView(arrangedSubviews: [nameLabel, roleLabel, avatarButton])
        textStack.axis = .vertical
        textStack.spacing = 5

        let row = UIStackView(arrangedSubviews: [avatarImageView, textStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        return wrapProfileCard(row)
    }

    private func makeReadOnlySection(_ readonly: ProfileReadonly) -> UIView {
        let stack = sectionStack(title: "Account")
        stack.addArrangedSubview(readOnlyRow("Name", readonly.name.isEmpty ? "Unnamed User" : readonly.name))
        stack.addArrangedSubview(readOnlyRow("Email", readonly.email))
        stack.addArrangedSubview(readOnlyRow("Team", readonly.team))
        stack.addArrangedSubview(readOnlyRow("Role", readonly.role))
        return wrapProfileCard(stack)
    }

    private func makeEditableSection() -> UIView {
        let stack = sectionStack(title: "Profile")
        var rows: [UIView] = []
        if requiresRegistrationCompletion {
            rows.append(labeledField("First Name", firstNameField))
            rows.append(labeledField("Last Name", lastNameField))
        }

        rows.append(contentsOf: [
            labeledField("Phone Number", phoneField),
            labeledField("Address", addressField),
            labeledField("Address 2", address2Field),
            labeledField("City", cityField),
            labeledField("State", stateButton),
            labeledField("County", countyButton),
            labeledField("ZIP Code", zipField),
        ])
        rows.forEach { stack.addArrangedSubview($0) }
        return wrapProfileCard(stack)
    }

    private func makeCompletionIntroSection() -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = "Complete Registration"
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 16, weight: .black)

        let detailLabel = UILabel()
        detailLabel.text = "Please finish your account profile before continuing into StatComm."
        detailLabel.textColor = AppTheme.secondaryText
        detailLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        detailLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 5
        return wrapProfileCard(stack)
    }

    private func sectionStack(title: String) -> UIStackView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 13, weight: .black)
        let stack = UIStackView(arrangedSubviews: [titleLabel])
        stack.axis = .vertical
        stack.spacing = 9
        return stack
    }

    private func readOnlyRow(_ label: String, _ value: String) -> UIView {
        let labelView = UILabel()
        labelView.text = label
        labelView.textColor = AppTheme.secondaryText
        labelView.font = .systemFont(ofSize: 12, weight: .bold)

        let valueView = UILabel()
        valueView.text = value
        valueView.textColor = AppTheme.darkText
        valueView.font = .systemFont(ofSize: 13, weight: .semibold)
        valueView.textAlignment = .right
        valueView.numberOfLines = 2

        let row = UIStackView(arrangedSubviews: [labelView, valueView])
        row.axis = .horizontal
        row.spacing = 10
        labelView.widthAnchor.constraint(equalToConstant: 82).isActive = true
        return row
    }

    private func labeledField(_ label: String, _ field: UIView) -> UIView {
        let labelView = UILabel()
        labelView.text = label
        labelView.textColor = AppTheme.secondaryText
        labelView.font = .systemFont(ofSize: 12, weight: .bold)

        let stack = UIStackView(arrangedSubviews: [labelView, field])
        stack.axis = .vertical
        stack.spacing = 5
        return stack
    }

    private func wrapProfileCard(_ content: UIView) -> UIView {
        let card = UIView()
        card.backgroundColor = AppTheme.cardBackground
        card.layer.cornerRadius = 10
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.black.withAlphaComponent(0.06).cgColor
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }

    private func styleField(_ field: UITextField) {
        field.borderStyle = .none
        field.backgroundColor = AppTheme.fieldBackground
        field.layer.cornerRadius = 8
        field.textColor = AppTheme.darkText
        field.font = .systemFont(ofSize: 14, weight: .semibold)
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
    }

    private func stylePickerButton(_ button: UIButton) {
        button.backgroundColor = AppTheme.fieldBackground
        button.layer.cornerRadius = 8
        button.contentHorizontalAlignment = .left
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        button.setTitleColor(AppTheme.darkText, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
    }

    private func loadAvatar(from urlString: String?) {
        guard let urlString, let url = URL(string: urlString) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async { self?.avatarImageView.image = image }
        }.resume()
    }

    @objc private func avatarTapped() {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func stateTapped() {
        guard let options = profileOptions else { return }
        let alert = UIAlertController(title: "State", message: nil, preferredStyle: .actionSheet)
        options.states.forEach { state in
            alert.addAction(UIAlertAction(title: state.name, style: .default) { [weak self] _ in
                self?.select(state)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceView = stateButton
        present(alert, animated: true)
    }

    private func select(_ state: ProfileState) {
        selectedState = state
        selectedCounty = nil
        stateButton.setTitle(state.name, for: .normal)
        countyButton.setTitle("Loading counties...", for: .normal)

        Task { [weak self] in
            guard let self else { return }
            do {
                let options = try await self.fetchProfileOptionsForCurrentMode(stateId: state.id)
                await MainActor.run {
                    self.profileOptions = options
                    self.selectedState = state
                    self.selectedCounty = nil
                    self.countyButton.setTitle("Select a county...", for: .normal)
                }
            } catch {
                await MainActor.run {
                    self.countyButton.setTitle("Unable to load counties", for: .normal)
                }
            }
        }
    }

    @objc private func countyTapped() {
        guard let counties = profileOptions?.counties, !counties.isEmpty else { return }
        let alert = UIAlertController(title: "County", message: nil, preferredStyle: .actionSheet)
        counties.forEach { county in
            alert.addAction(UIAlertAction(title: county.name, style: .default) { [weak self] _ in
                self?.selectedCounty = county
                self?.countyButton.setTitle(county.name, for: .normal)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceView = countyButton
        present(alert, animated: true)
    }

    @objc private func saveTapped() {
        view.endEditing(true)
        guard let selectedState, let selectedCounty else {
            showStatus("Please select a state and county.", isError: true)
            return
        }

        let request = ProfileUpdateRequest(
            firstName: requiresRegistrationCompletion ? trimmed(firstNameField) : nil,
            lastName: requiresRegistrationCompletion ? trimmed(lastNameField) : nil,
            addressA: trimmed(addressField),
            addressB: trimmed(address2Field),
            city: trimmed(cityField),
            zip: trimmed(zipField),
            stateId: selectedState.id,
            countyName: selectedCounty.name,
            cellphone: trimmed(phoneField),
            avatarData: selectedAvatarData
        )

        guard !request.addressA.isEmpty, !request.city.isEmpty, !request.zip.isEmpty, !request.cellphone.isEmpty else {
            showStatus("Please complete all required fields.", isError: true)
            return
        }

        if requiresRegistrationCompletion,
           (request.firstName?.isEmpty != false || request.lastName?.isEmpty != false) {
            showStatus("Please complete all required fields.", isError: true)
            return
        }

        setSaving(true)
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await StatCommAPI.shared.updateCurrentUserProfile(request, completion: self.requiresRegistrationCompletion)
                await MainActor.run {
                    self.selectedAvatarData = nil
                    self.setSaving(false)
                    if self.requiresRegistrationCompletion {
                        UserDefaults.standard.set(false, forKey: "userNeedsProfileCompletion")
                        self.showStatus("Registration complete.", isError: false)
                        NotificationCenter.default.post(name: .accountProfileDidUpdate, object: nil)
                        self.onProfileCompleted?()
                    } else {
                        self.showStatus("Profile updated.", isError: false)
                        NotificationCenter.default.post(name: .accountProfileDidUpdate, object: nil)
                    }
                }
            } catch {
                AppDiagnostics.error("Profile save failed", error: error, context: [
                    "screen": "profile",
                    "action": "save"
                ])
                await MainActor.run {
                    self.setSaving(false)
                    self.showStatus(Self.profileSaveMessage(for: error), isError: true)
                }
            }
        }
    }

    private static func profileSaveMessage(for error: Error) -> String {
        if case StatCommAPIError.httpError(let status, _) = error {
            if status == 422 {
                return "Please check the required fields and try again."
            }
            return "Unable to save your profile. Server returned \(status)."
        }

        return "Unable to save your profile."
    }

    private func trimmed(_ field: UITextField) -> String {
        field.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func setSaving(_ saving: Bool, title: String? = nil) {
        saveButton.isEnabled = !saving
        saveButton.alpha = saving ? 0.65 : 1
        let defaultTitle = isRequiredCompletion ? "Complete Registration" : "Save Profile"
        saveButton.configuration?.title = title ?? (saving ? "Saving..." : defaultTitle)
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusLabel.text = message
        statusLabel.textColor = isError ? UIColor.systemRed : AppTheme.secondaryText
        statusLabel.isHidden = false
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}

extension ProfileViewController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else { return }

        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            guard let image = object as? UIImage else { return }
            let resized = image.scaledForProfileAvatarUpload()
            let data = resized.jpegData(compressionQuality: 0.82)
            DispatchQueue.main.async {
                self?.avatarImageView.image = resized
                self?.selectedAvatarData = data
            }
        }
    }
}

extension ProfileViewController: UITextFieldDelegate {
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        guard textField === phoneField else { return true }
        let current = textField.text ?? ""
        guard let textRange = Range(range, in: current) else { return false }
        let updated = current.replacingCharacters(in: textRange, with: string)
        textField.text = formattedPhone(updated)
        return false
    }

    private func formattedPhone(_ value: String) -> String {
        let digits = value.filter(\.isNumber).prefix(10)
        let text = String(digits)
        if text.count <= 3 { return text.isEmpty ? "" : "(\(text)" }
        if text.count <= 6 {
            let area = text.prefix(3)
            let prefix = text.dropFirst(3)
            return "(\(area)) \(prefix)"
        }
        let area = text.prefix(3)
        let prefix = text.dropFirst(3).prefix(3)
        let line = text.dropFirst(6)
        return "(\(area)) \(prefix)-\(line)"
    }
}

private extension UIImage {
    func scaledForProfileAvatarUpload(maxDimension: CGFloat = 900) -> UIImage {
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

final class SettingsViewController: UIViewController {
    private struct NotificationSetting {
        let key: String
        let defaultsKey: String
        let title: String
        let detail: String
    }

    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let stackView = UIStackView()
    private let statusLabel = UILabel()
    private let saveButton = UIButton(type: .system)
    private var settingSwitches: [String: UISwitch] = [:]
    private var loadTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?

    private let notificationSettings: [NotificationSetting] = [
        NotificationSetting(
            key: "inboundEMS",
            defaultsKey: "userInboundEMSNotifications",
            title: "Inbound EMS notifications",
            detail: "Notify me when an inbound patient is attached to my care team."
        ),
        NotificationSetting(
            key: "cardiac",
            defaultsKey: "userCardiacNotifications",
            title: "Cardiac alerts",
            detail: "Notify me when a cardiac alert is declared."
        ),
        NotificationSetting(
            key: "trauma",
            defaultsKey: "userTraumaNotifications",
            title: "Trauma alerts",
            detail: "Notify me when a trauma alert is declared."
        ),
        NotificationSetting(
            key: "stroke",
            defaultsKey: "userStrokeNotifications",
            title: "Stroke alerts",
            detail: "Notify me when a stroke alert is declared."
        )
    ]

    deinit {
        loadTask?.cancel()
        saveTask?.cancel()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nil
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
        applyStoredSettings()
        setCleanState()
        refreshSettings()
    }

    private func configureNavigation() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.logoBackground
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.16)
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.compactAppearance = appearance
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        contentView.translatesAutoresizingMaskIntoConstraints = false

        stackView.axis = .vertical
        stackView.spacing = 10
        stackView.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.textColor = AppTheme.secondaryText
        statusLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true

        var configuration = UIButton.Configuration.filled()
        configuration.title = "Save Settings"
        configuration.cornerStyle = .fixed
        configuration.baseBackgroundColor = AppTheme.primary
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
        saveButton.configuration = configuration
        saveButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
        saveButton.addTarget(self, action: #selector(saveSettings), for: .touchUpInside)
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            stackView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -20)
        ])

        stackView.addArrangedSubview(makeProfileCard())
        stackView.addArrangedSubview(makeNotificationSettingsCard())
    }

    private func makeProfileCard() -> UIView {
        let avatar = AccountAvatarButton()
        avatar.configureFromStoredUser()
        avatar.translatesAutoresizingMaskIntoConstraints = false

        let nameLabel = UILabel()
        nameLabel.text = displayName
        nameLabel.textColor = AppTheme.darkText
        nameLabel.font = .systemFont(ofSize: 18, weight: .heavy)

        let roleLabel = UILabel()
        roleLabel.text = UserDefaults.standard.string(forKey: "userRole") ?? "StatComm"
        roleLabel.textColor = AppTheme.secondaryText
        roleLabel.font = .systemFont(ofSize: 13, weight: .semibold)

        let unitLabel = UILabel()
        if AccountMenu.isEMSUser, let unitId = UserDefaults.standard.object(forKey: "userAttachedUnitId") as? Int {
            let unitName = UserDefaults.standard.string(forKey: "userAttachedUnitName")
            unitLabel.text = unitName?.isEmpty == false ? unitName : "Unit \(unitId)"
        } else {
            unitLabel.text = nil
        }
        unitLabel.textColor = AppTheme.secondaryText
        unitLabel.font = .systemFont(ofSize: 13, weight: .regular)

        let emailLabel = UILabel()
        emailLabel.text = UserDefaults.standard.string(forKey: "userEmail")
        emailLabel.textColor = AppTheme.secondaryText
        emailLabel.font = .systemFont(ofSize: 13, weight: .regular)
        emailLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [nameLabel, roleLabel, unitLabel, emailLabel])
        textStack.axis = .vertical
        textStack.spacing = 4

        let row = UIStackView(arrangedSubviews: [avatar, textStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false

        let card = UIView()
        card.backgroundColor = AppTheme.cardBackground
        card.layer.cornerRadius = 8
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        card.addSubview(row)

        NSLayoutConstraint.activate([
            avatar.widthAnchor.constraint(equalToConstant: 46),
            avatar.heightAnchor.constraint(equalToConstant: 46),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            row.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])

        return card
    }

    private func makeNotificationSettingsCard() -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = "Account Settings"
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 17, weight: .heavy)

        let subtitleLabel = UILabel()
        subtitleLabel.text = "Choose which patient notifications you want to receive."
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = .systemFont(ofSize: 13, weight: .regular)
        subtitleLabel.numberOfLines = 0

        let headerStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        headerStack.axis = .vertical
        headerStack.spacing = 3

        let rowsStack = UIStackView()
        rowsStack.axis = .vertical
        rowsStack.spacing = 8

        visibleNotificationSettings.forEach { setting in
            rowsStack.addArrangedSubview(makeSettingRow(setting))
        }

        let footerStack = UIStackView(arrangedSubviews: [statusLabel, saveButton])
        footerStack.axis = .horizontal
        footerStack.alignment = .center
        footerStack.spacing = 12

        let contentStack = UIStackView(arrangedSubviews: [headerStack, rowsStack, footerStack])
        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        let card = UIView()
        card.backgroundColor = AppTheme.cardBackground
        card.layer.cornerRadius = 8
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        card.addSubview(contentStack)

        NSLayoutConstraint.activate([
            saveButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 132),
            contentStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            contentStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            contentStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])

        return card
    }

    private func makeSettingRow(_ setting: NotificationSetting) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = setting.title
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 14, weight: .bold)

        let detailLabel = UILabel()
        detailLabel.text = setting.detail
        detailLabel.textColor = AppTheme.secondaryText
        detailLabel.font = .systemFont(ofSize: 12, weight: .regular)
        detailLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        textStack.axis = .vertical
        textStack.spacing = 2

        let control = UISwitch()
        control.onTintColor = AppTheme.primary
        control.addTarget(self, action: #selector(settingChanged), for: .valueChanged)
        settingSwitches[setting.key] = control

        let row = UIStackView(arrangedSubviews: [textStack, control])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false

        let wrapper = UIView()
        wrapper.backgroundColor = AppTheme.contentBackground
        wrapper.layer.cornerRadius = 8
        wrapper.layer.borderWidth = 1
        wrapper.layer.borderColor = UIColor.black.withAlphaComponent(0.06).cgColor
        wrapper.addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -12),
            row.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -10)
        ])

        return wrapper
    }

    private func applyStoredSettings() {
        let defaults = UserDefaults.standard
        visibleNotificationSettings.forEach { setting in
            settingSwitches[setting.key]?.isOn = defaults.bool(forKey: setting.defaultsKey)
        }
        if AccountMenu.isEMSUser {
            defaults.set(false, forKey: "userInboundEMSNotifications")
        }
    }

    private func refreshSettings() {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            do {
                _ = try await StatCommAPI.shared.refreshCurrentUser()
                await MainActor.run {
                    self?.applyStoredSettings()
                    self?.setCleanState()
                }
            } catch {
                await MainActor.run {
                    self?.showStatus("Unable to refresh settings.", isError: true)
                }
            }
        }
    }

    @objc private func settingChanged() {
        saveButton.isEnabled = true
        saveButton.alpha = 1
        statusLabel.isHidden = true
    }

    @objc private func saveSettings() {
        let settings = UserNotificationSettings(
            cardiacNotifications: settingSwitches["cardiac"]?.isOn ?? false,
            traumaNotifications: settingSwitches["trauma"]?.isOn ?? false,
            strokeNotifications: settingSwitches["stroke"]?.isOn ?? false,
            inboundEMSNotifications: AccountMenu.isEMSUser ? false : (settingSwitches["inboundEMS"]?.isOn ?? false)
        )

        setSaving(true)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do {
                _ = try await StatCommAPI.shared.updateCurrentUserSettings(settings)
                await MainActor.run {
                    self?.applyStoredSettings()
                    self?.setCleanState()
                    self?.showStatus("Settings saved.", isError: false)
                }
            } catch {
                await MainActor.run {
                    self?.setSaving(false)
                    self?.showStatus("Unable to save settings.", isError: true)
                }
            }
        }
    }

    private func setSaving(_ isSaving: Bool) {
        saveButton.isEnabled = !isSaving
        saveButton.alpha = isSaving ? 0.65 : 1
        saveButton.configuration?.title = isSaving ? "Saving..." : "Save Settings"
    }

    private func setCleanState() {
        setSaving(false)
        saveButton.isEnabled = false
        saveButton.alpha = 0.65
    }

    private var visibleNotificationSettings: [NotificationSetting] {
        notificationSettings.filter { setting in
            !(AccountMenu.isEMSUser && setting.key == "inboundEMS")
        }
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusLabel.text = message
        statusLabel.textColor = isError ? UIColor.systemRed : AppTheme.secondaryText
        statusLabel.isHidden = false
    }

    private var displayName: String {
        let defaults = UserDefaults.standard
        let first = defaults.string(forKey: "userFirstName")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let last = defaults.string(forKey: "userLastName")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
        return name.isEmpty ? (defaults.string(forKey: "userEmail") ?? "Account") : name
    }
}
