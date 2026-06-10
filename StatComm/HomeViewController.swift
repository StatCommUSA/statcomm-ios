import UIKit

extension Notification.Name {
    static let communicationRequestShouldOpen = Notification.Name("CommunicationRequestShouldOpen")
}

struct PendingCommunicationRequest {
    let id: Int
    let type: String
    let patientId: Int?
    let requiresAnswer: Bool

    var isConsult: Bool {
        type == "consult_request"
    }

    var isMonitorOnlyConsult: Bool {
        guard isConsult else { return false }
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return role == "nurse administrator" || role == "nursing administrator"
    }

    var title: String {
        if requiresAnswer {
            return "Only Available Provider"
        }

        if isMonitorOnlyConsult {
            return "Monitor consult?"
        }

        return isConsult ? "Accept EMS consult?" : "Answer call?"
    }

    var subtitle: String {
        if requiresAnswer {
            return "You are the only provider who can take this consult."
        }

        return ""
    }

    init(id: Int, type: String, patientId: Int?, requiresAnswer: Bool = false) {
        self.id = id
        self.type = type
        self.patientId = patientId
        self.requiresAnswer = requiresAnswer
    }
}

@MainActor
final class CommunicationRequestCoordinator {
    static let shared = CommunicationRequestCoordinator()

    private(set) var pendingRequest: PendingCommunicationRequest?
    private var resolvedRequestIds = Set<Int>()

    private init() {}

    func receive(_ request: PendingCommunicationRequest) {
        guard !resolvedRequestIds.contains(request.id) else { return }

        if pendingRequest?.id == request.id {
            return
        }

        pendingRequest = request
        NotificationCenter.default.post(
            name: .communicationRequestShouldOpen,
            object: self,
            userInfo: ["request": request]
        )
    }

    func consumePendingRequest() -> PendingCommunicationRequest? {
        let request = pendingRequest
        pendingRequest = nil
        return request
    }

    func clearPendingRequest(id: Int, markResolved: Bool = false) {
        if pendingRequest?.id == id {
            pendingRequest = nil
        }

        if markResolved {
            resolvedRequestIds.insert(id)
            if resolvedRequestIds.count > 100 {
                resolvedRequestIds.removeAll(keepingCapacity: true)
                resolvedRequestIds.insert(id)
            }
        }
    }
}

final class MainTabBarController: UITabBarController {
    private var didCheckUnitAssignment = false
    private let radioControlsView = RadioControlsView()
    private let transmissionBanner = UIView()
    private let transmissionIcon = UIImageView(image: UIImage(systemName: "waveform"))
    private let transmissionTitleLabel = UILabel()
    private let transmissionSubtitleLabel = UILabel()
    private let communicationPromptBanner = UIView()
    private let communicationPromptTitleLabel = UILabel()
    private let communicationPromptSubtitleLabel = UILabel()
    private let communicationAcceptButton = UIButton(type: .system)
    private let communicationDeclineButton = UIButton(type: .system)
    private let communicationPromptButtonStack = UIStackView()
    private var communicationPromptButtonStackWidthConstraint: NSLayoutConstraint?
    private var transmissionBannerHideWorkItem: DispatchWorkItem?
    private var pendingCommunicationRequest: PendingCommunicationRequest?
    private let transmitContentInset: CGFloat = 86

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        configureTabs()
        configureAppearance()
        configureRadioControls()
        configureTransmissionBanner()
        configureCommunicationPromptBanner()
        configureTransmissionObservers()
        configureCommunicationRequestObserver()
        RadioService.shared.reconnectIfNeeded()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        checkUnitAssignmentIfNeeded()
        EMSLocationUpdateManager.shared.refreshEligibility()
        if let request = CommunicationRequestCoordinator.shared.consumePendingRequest() {
            presentCommunicationPrompt(request)
        }
    }

    private func configureTabs() {
        let dashboard = DashboardViewController()
        dashboard.tabBarItem = UITabBarItem(
            title: "Dashboard",
            image: UIImage(systemName: "gauge.with.dots.needle.bottom.50percent"),
            selectedImage: UIImage(systemName: "gauge.with.dots.needle.bottom.50percent")
        )

        var tabs = [
            UINavigationController(rootViewController: dashboard)
        ]

        if isHousekeepingUser {
            let bedBoard = BedBoardViewController()
            bedBoard.tabBarItem = UITabBarItem(
                title: "Beds",
                image: UIImage(systemName: "bed.double"),
                selectedImage: UIImage(systemName: "bed.double.fill")
            )
            tabs.append(UINavigationController(rootViewController: bedBoard))
            tabs.forEach { $0.additionalSafeAreaInsets.bottom = transmitContentInset }
            viewControllers = tabs
            return
        }

        let patients = PatientsViewController()
        patients.tabBarItem = UITabBarItem(
            title: "Patients",
            image: UIImage(systemName: "person.2"),
            selectedImage: UIImage(systemName: "person.2.fill")
        )

        let diversion = DiversionViewController()
        diversion.tabBarItem = UITabBarItem(
            title: "Diversion",
            image: UIImage(systemName: "cross.case"),
            selectedImage: UIImage(systemName: "cross.case.fill")
        )

        tabs.append(contentsOf: [
            UINavigationController(rootViewController: patients),
            UINavigationController(rootViewController: diversion)
        ])

        if shouldShowBeds {
            let bedBoard = BedBoardViewController()
            bedBoard.tabBarItem = UITabBarItem(
                title: "Beds",
                image: UIImage(systemName: "bed.double"),
                selectedImage: UIImage(systemName: "bed.double.fill")
            )
            tabs.append(UINavigationController(rootViewController: bedBoard))
        }

        tabs.forEach { $0.additionalSafeAreaInsets.bottom = transmitContentInset }
        viewControllers = tabs
    }

    private var shouldShowBeds: Bool {
        let role = currentRole

        return role == "nurse" ||
            role == "nurse administrator" ||
            role == "nursing administrator" ||
            role == "system administrator" ||
            role == "state administrator" ||
            role == "er physician" ||
            role == "emergency physician"
    }

    private var currentRole: String {
        UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
    }

    private var isHousekeepingUser: Bool {
        currentRole == "housekeeping"
    }

    private func configureAppearance() {
        tabBar.tintColor = AppTheme.primary
        tabBar.unselectedItemTintColor = AppTheme.mutedText

        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.panel
        appearance.stackedLayoutAppearance.selected.iconColor = AppTheme.primary
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: AppTheme.primary]
        appearance.stackedLayoutAppearance.normal.iconColor = AppTheme.mutedText
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: AppTheme.mutedText]

        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
    }

    private func configureRadioControls() {
        additionalSafeAreaInsets.top = 0

        radioControlsView.onChannelTapped = { [weak self] in
            self?.presentRadioChannelSelector()
        }
        radioControlsView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(radioControlsView)

        NSLayoutConstraint.activate([
            radioControlsView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            radioControlsView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            radioControlsView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            radioControlsView.bottomAnchor.constraint(equalTo: tabBar.topAnchor)
        ])
    }

    private func configureTransmissionBanner() {
        transmissionBanner.backgroundColor = AppTheme.logoBackground
        transmissionBanner.layer.cornerRadius = 12
        transmissionBanner.layer.shadowColor = UIColor.black.cgColor
        transmissionBanner.layer.shadowOpacity = 0.18
        transmissionBanner.layer.shadowRadius = 12
        transmissionBanner.layer.shadowOffset = CGSize(width: 0, height: 6)
        transmissionBanner.alpha = 0
        transmissionBanner.transform = CGAffineTransform(translationX: 0, y: -18)
        transmissionBanner.translatesAutoresizingMaskIntoConstraints = false

        transmissionIcon.tintColor = .white
        transmissionIcon.contentMode = .scaleAspectFit
        transmissionIcon.translatesAutoresizingMaskIntoConstraints = false

        transmissionTitleLabel.textColor = .white
        transmissionTitleLabel.font = .systemFont(ofSize: 13, weight: .heavy)
        transmissionTitleLabel.numberOfLines = 1

        transmissionSubtitleLabel.textColor = UIColor.white.withAlphaComponent(0.78)
        transmissionSubtitleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        transmissionSubtitleLabel.numberOfLines = 1

        let labelStack = UIStackView(arrangedSubviews: [transmissionTitleLabel, transmissionSubtitleLabel])
        labelStack.axis = .vertical
        labelStack.spacing = 1
        labelStack.translatesAutoresizingMaskIntoConstraints = false

        transmissionBanner.addSubview(transmissionIcon)
        transmissionBanner.addSubview(labelStack)
        view.addSubview(transmissionBanner)

        NSLayoutConstraint.activate([
            transmissionBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            transmissionBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            transmissionBanner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            transmissionBanner.heightAnchor.constraint(equalToConstant: 48),

            transmissionIcon.leadingAnchor.constraint(equalTo: transmissionBanner.leadingAnchor, constant: 14),
            transmissionIcon.centerYAnchor.constraint(equalTo: transmissionBanner.centerYAnchor),
            transmissionIcon.widthAnchor.constraint(equalToConstant: 20),
            transmissionIcon.heightAnchor.constraint(equalToConstant: 20),

            labelStack.leadingAnchor.constraint(equalTo: transmissionIcon.trailingAnchor, constant: 10),
            labelStack.trailingAnchor.constraint(equalTo: transmissionBanner.trailingAnchor, constant: -14),
            labelStack.centerYAnchor.constraint(equalTo: transmissionBanner.centerYAnchor)
        ])
    }

    private func configureTransmissionObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleIncomingTransmissionStart(_:)),
            name: .radioIncomingTransmissionDidStart,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleIncomingTransmissionStop(_:)),
            name: .radioIncomingTransmissionDidStop,
            object: nil
        )
    }

    private func configureCommunicationRequestObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleCommunicationRequestOpen(_:)),
            name: .communicationRequestShouldOpen,
            object: nil
        )
    }

    @objc private func handleIncomingTransmissionStart(_ notification: Notification) {
        let speaker = notification.userInfo?["speaker"] as? String
        showTransmissionBanner(speaker: speaker)
    }

    @objc private func handleIncomingTransmissionStop(_ notification: Notification) {
        hideTransmissionBanner()
    }

    private func showTransmissionBanner(speaker: String?) {
        transmissionBannerHideWorkItem?.cancel()
        transmissionTitleLabel.text = "Incoming transmission"
        transmissionSubtitleLabel.text = speaker?.isEmpty == false ? speaker : "Radio channel"

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.transmissionBanner.alpha = 1
            self.transmissionBanner.transform = .identity
        }

        let workItem = DispatchWorkItem { [weak self] in
            self?.hideTransmissionBanner()
        }
        transmissionBannerHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: workItem)
    }

    private func hideTransmissionBanner() {
        transmissionBannerHideWorkItem?.cancel()
        transmissionBannerHideWorkItem = nil

        UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseIn, .allowUserInteraction]) {
            self.transmissionBanner.alpha = 0
            self.transmissionBanner.transform = CGAffineTransform(translationX: 0, y: -18)
        }
    }

    @objc private func handleCommunicationRequestOpen(_ notification: Notification) {
        if let request = notification.userInfo?["request"] as? PendingCommunicationRequest {
            CommunicationRequestCoordinator.shared.clearPendingRequest(id: request.id)
            presentCommunicationPrompt(request)
            return
        }

        if let request = CommunicationRequestCoordinator.shared.consumePendingRequest() {
            presentCommunicationPrompt(request)
        }
    }

    private func configureCommunicationPromptBanner() {
        communicationPromptBanner.backgroundColor = AppTheme.panel
        communicationPromptBanner.layer.cornerRadius = 12
        communicationPromptBanner.layer.borderWidth = 1
        communicationPromptBanner.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        communicationPromptBanner.layer.shadowColor = UIColor.black.cgColor
        communicationPromptBanner.layer.shadowOpacity = 0.18
        communicationPromptBanner.layer.shadowRadius = 14
        communicationPromptBanner.layer.shadowOffset = CGSize(width: 0, height: 6)
        communicationPromptBanner.alpha = 0
        communicationPromptBanner.transform = CGAffineTransform(translationX: 0, y: -18)
        communicationPromptBanner.translatesAutoresizingMaskIntoConstraints = false

        communicationPromptTitleLabel.textColor = .white
        communicationPromptTitleLabel.font = .systemFont(ofSize: 16, weight: .heavy)
        communicationPromptTitleLabel.numberOfLines = 2
        communicationPromptTitleLabel.textAlignment = .left

        communicationPromptSubtitleLabel.textColor = UIColor.white.withAlphaComponent(0.78)
        communicationPromptSubtitleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        communicationPromptSubtitleLabel.numberOfLines = 2

        communicationAcceptButton.setTitle("Yes", for: .normal)
        communicationAcceptButton.setTitleColor(.white, for: .normal)
        communicationAcceptButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .heavy)
        communicationAcceptButton.backgroundColor = AppTheme.success
        communicationAcceptButton.layer.cornerRadius = 8
        communicationAcceptButton.addTarget(self, action: #selector(acceptCommunicationPrompt), for: .touchUpInside)
        communicationAcceptButton.widthAnchor.constraint(equalToConstant: 58).isActive = true

        communicationDeclineButton.setTitle("No", for: .normal)
        communicationDeclineButton.setTitleColor(.white, for: .normal)
        communicationDeclineButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .heavy)
        communicationDeclineButton.backgroundColor = AppTheme.danger
        communicationDeclineButton.layer.cornerRadius = 8
        communicationDeclineButton.addTarget(self, action: #selector(declineCommunicationPrompt), for: .touchUpInside)
        communicationDeclineButton.widthAnchor.constraint(equalToConstant: 58).isActive = true

        let labelStack = UIStackView(arrangedSubviews: [communicationPromptTitleLabel, communicationPromptSubtitleLabel])
        labelStack.axis = .vertical
        labelStack.spacing = 3
        labelStack.setContentCompressionResistancePriority(.required, for: .vertical)
        labelStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        communicationPromptButtonStack.axis = .horizontal
        communicationPromptButtonStack.spacing = 8
        communicationPromptButtonStack.distribution = .fillEqually
        communicationPromptButtonStack.addArrangedSubview(communicationAcceptButton)
        communicationPromptButtonStack.addArrangedSubview(communicationDeclineButton)
        communicationPromptButtonStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [labelStack, communicationPromptButtonStack])
        stack.axis = .vertical
        stack.alignment = .trailing
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        communicationPromptBanner.addSubview(stack)
        view.addSubview(communicationPromptBanner)
        communicationPromptButtonStackWidthConstraint = communicationPromptButtonStack.widthAnchor.constraint(equalToConstant: 124)

        NSLayoutConstraint.activate([
            communicationPromptBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            communicationPromptBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            communicationPromptBanner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 64),
            communicationPromptBanner.heightAnchor.constraint(greaterThanOrEqualToConstant: 88),
            communicationPromptButtonStackWidthConstraint!,

            stack.leadingAnchor.constraint(equalTo: communicationPromptBanner.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: communicationPromptBanner.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: communicationPromptBanner.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: communicationPromptBanner.bottomAnchor, constant: -10),
            labelStack.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            labelStack.trailingAnchor.constraint(equalTo: stack.trailingAnchor)
        ])
    }

    private func presentCommunicationPrompt(_ request: PendingCommunicationRequest) {
        pendingCommunicationRequest = request
        selectedIndex = 0
        if let navigationController = selectedViewController as? UINavigationController {
            navigationController.popToRootViewController(animated: false)
        }

        communicationPromptTitleLabel.text = request.title
        communicationPromptSubtitleLabel.text = request.subtitle
        communicationPromptSubtitleLabel.isHidden = request.subtitle.isEmpty
        communicationAcceptButton.isEnabled = true
        communicationDeclineButton.isEnabled = !request.requiresAnswer
        communicationDeclineButton.isHidden = request.requiresAnswer
        communicationPromptButtonStackWidthConstraint?.constant = request.requiresAnswer ? 58 : 124
        communicationAcceptButton.alpha = 1
        communicationDeclineButton.alpha = 1

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.communicationPromptBanner.alpha = 1
            self.communicationPromptBanner.transform = .identity
        }
    }

    private func hideCommunicationPrompt() {
        UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseIn, .allowUserInteraction]) {
            self.communicationPromptBanner.alpha = 0
            self.communicationPromptBanner.transform = CGAffineTransform(translationX: 0, y: -18)
        }
    }

    @objc private func acceptCommunicationPrompt() {
        guard let request = pendingCommunicationRequest else { return }
        communicationAcceptButton.isEnabled = false
        communicationDeclineButton.isEnabled = false
        communicationAcceptButton.alpha = 0.55
        communicationDeclineButton.alpha = 0.55

        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.answerCommunicationRequest(id: request.id)
                if let channel = response.channel {
                    await RadioService.shared.connect(to: channel)
                } else {
                    AppDiagnostics.warning("Communication prompt returned no radio channel", context: [
                        "screen": "dashboard",
                        "action": "communication_answer",
                        "request_id": String(request.id),
                        "notification_type": request.type
                    ])
                }

                await MainActor.run {
                    CommunicationRequestCoordinator.shared.clearPendingRequest(id: request.id, markResolved: true)
                    self?.pendingCommunicationRequest = nil
                    self?.hideCommunicationPrompt()
                    if let patientId = response.patientId ?? request.patientId {
                        self?.openPatient(patientId)
                    }
                }
            } catch {
                AppDiagnostics.error("Communication prompt answer failed", error: error, context: [
                    "screen": "dashboard",
                    "action": "communication_answer",
                    "request_id": String(request.id),
                    "notification_type": request.type
                ])
                await MainActor.run {
                    self?.communicationAcceptButton.isEnabled = true
                    self?.communicationDeclineButton.isEnabled = true
                    self?.communicationAcceptButton.alpha = 1
                    self?.communicationDeclineButton.alpha = 1
                }
            }
        }
    }

    @objc private func declineCommunicationPrompt() {
        guard let request = pendingCommunicationRequest else { return }

        if request.requiresAnswer {
            return
        }

        if !request.isConsult || !isCurrentUserERPhysician {
            CommunicationRequestCoordinator.shared.clearPendingRequest(id: request.id, markResolved: true)
            pendingCommunicationRequest = nil
            hideCommunicationPrompt()
            return
        }

        communicationAcceptButton.isEnabled = false
        communicationDeclineButton.isEnabled = false
        communicationAcceptButton.alpha = 0.55
        communicationDeclineButton.alpha = 0.55

        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.declineCommunicationRequest(id: request.id)
                await MainActor.run {
                    if response.status == "only_provider" {
                        CommunicationRequestCoordinator.shared.clearPendingRequest(id: request.id)
                        self?.presentCommunicationPrompt(PendingCommunicationRequest(
                            id: request.id,
                            type: request.type,
                            patientId: response.patientId ?? request.patientId,
                            requiresAnswer: true
                        ))
                    } else {
                        CommunicationRequestCoordinator.shared.clearPendingRequest(id: request.id, markResolved: true)
                        self?.pendingCommunicationRequest = nil
                        self?.hideCommunicationPrompt()
                    }
                }
            } catch {
                AppDiagnostics.error("Communication prompt decline failed", error: error, context: [
                    "screen": "dashboard",
                    "action": "communication_decline",
                    "request_id": String(request.id),
                    "notification_type": request.type
                ])
                await MainActor.run {
                    self?.communicationAcceptButton.isEnabled = true
                    self?.communicationDeclineButton.isEnabled = true
                    self?.communicationAcceptButton.alpha = 1
                    self?.communicationDeclineButton.alpha = 1
                }
            }
        }
    }

    private var isCurrentUserERPhysician: Bool {
        UserDefaults.standard.string(forKey: "userRole")?.lowercased() == "er physician"
    }

    private func openPatient(_ patientId: Int) {
        guard
            let viewControllers,
            viewControllers.indices.contains(1),
            let navigationController = viewControllers[1] as? UINavigationController
        else { return }

        selectedIndex = 1
        navigationController.popToRootViewController(animated: false)

        if let patientsViewController = navigationController.viewControllers.first as? PatientsViewController {
            patientsViewController.showPatient(id: patientId)
        }
    }

    private func presentRadioChannelSelector() {
        let selector = RadioChannelSelectViewController()
        let navigationController = UINavigationController(rootViewController: selector)
        if let sheet = navigationController.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(navigationController, animated: true)
    }

    private func checkUnitAssignmentIfNeeded() {
        guard !didCheckUnitAssignment else { return }
        didCheckUnitAssignment = true

        Task { [weak self] in
            _ = try? await StatCommAPI.shared.refreshCurrentUser()
            await MainActor.run {
                guard let self, AccountMenu.needsUnitSelection, self.presentedViewController == nil else { return }
                AccountMenu.showUnitSelection(from: self, required: true)
            }
        }
    }
}

extension MainTabBarController: UITabBarControllerDelegate {
    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        guard
            let viewControllers,
            viewControllers.indices.contains(1),
            viewController === viewControllers[1],
            let navigationController = viewController as? UINavigationController
        else { return }

        navigationController.popToRootViewController(animated: true)
    }
}

final class DashboardViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let refreshControl = UIRefreshControl()
    private let contentStack = UIStackView()
    private let countBadge = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let messageLabel = UILabel()
    private let realtimeClient = RealtimeClient.shared
    private let newPatientButton = UIButton(type: .system)
    private let consultButton = UIButton(type: .system)
    private let verbalReportButton = UIButton(type: .system)
    private let communicationActionsStack = UIStackView()
    private var isLoadingDashboard = false
    private var needsDashboardReload = false
    private var isCommunicationRequestInFlight = false
    private var hasActiveConsult = false
    private var activeConsultRequestId: Int?
    private var activeConsultPatientId: Int?
    private var recentlyCancelledConsultRequestIds: Set<Int> = []
    private var dashboardRefreshTimer: Timer?
    private var verbalReportCooldownTimer: Timer?
    private var housekeepingStatuses: [BedBoardStatusOption] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
        configureRealtime()
        configureAppLifecycleObservers()
        loadDashboard(showLoadingMessage: true)
    }

    deinit {
        stopDashboardRefreshTimer()
        stopVerbalReportCooldownTimer()
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        configureRealtime()
        realtimeClient.connect()
        startDashboardRefreshTimer()
        startVerbalReportCooldownTimerIfNeeded()
        loadDashboard()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopDashboardRefreshTimer()
        stopVerbalReportCooldownTimer()
        realtimeClient.disconnect()
    }

    private func configureNavigation() {
        title = nil
        navigationController?.navigationBar.prefersLargeTitles = false
        AccountMenu.install(on: self)
        configureNavigationAppearance()
    }

    private func configureNavigationAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.logoBackground
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.08)
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]

        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.compactAppearance = appearance
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        titleLabel.text = "Dashboard"
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 16, weight: .bold)

        subtitleLabel.text = "Loading active reports."
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        subtitleLabel.numberOfLines = 0

        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.isHidden = true

        countBadge.text = "Loading"
        countBadge.textColor = UIColor(red: 0.03, green: 0.26, blue: 0.60, alpha: 1)
        countBadge.font = .systemFont(ofSize: 12, weight: .bold)
        countBadge.textAlignment = .center
        countBadge.backgroundColor = UIColor(red: 0.93, green: 0.96, blue: 1.00, alpha: 1)
        countBadge.layer.cornerRadius = 13
        countBadge.layer.masksToBounds = true

        AppTheme.stylePrimaryButton(newPatientButton, title: "New Patient")
        newPatientButton.addTarget(self, action: #selector(newPatientTapped), for: .touchUpInside)
        newPatientButton.heightAnchor.constraint(equalToConstant: 38).isActive = true
        newPatientButton.isHidden = !canCreatePatients

        AppTheme.stylePrimaryButton(consultButton, title: "Consult")
        consultButton.addTarget(self, action: #selector(consultTapped), for: .touchUpInside)
        consultButton.heightAnchor.constraint(equalToConstant: 36).isActive = true

        verbalReportButton.configuration = nil
        verbalReportButton.setTitle("Verbal Report", for: .normal)
        verbalReportButton.setTitleColor(AppTheme.primary, for: .normal)
        verbalReportButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .heavy)
        verbalReportButton.backgroundColor = UIColor.white
        verbalReportButton.layer.cornerRadius = 8
        verbalReportButton.layer.borderWidth = 1
        verbalReportButton.layer.borderColor = AppTheme.primary.withAlphaComponent(0.38).cgColor
        verbalReportButton.addTarget(self, action: #selector(verbalReportTapped), for: .touchUpInside)
        verbalReportButton.heightAnchor.constraint(equalToConstant: 36).isActive = true

        communicationActionsStack.axis = .horizontal
        communicationActionsStack.spacing = 8
        communicationActionsStack.distribution = .fillEqually
        communicationActionsStack.addArrangedSubview(consultButton)
        communicationActionsStack.addArrangedSubview(verbalReportButton)
        communicationActionsStack.isHidden = !canRequestCommunication

        scrollView.alwaysBounceVertical = true
        refreshControl.tintColor = AppTheme.primary
        refreshControl.addTarget(self, action: #selector(refreshDashboardPulled), for: .valueChanged)
        scrollView.refreshControl = refreshControl
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        contentStack.axis = .vertical
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        contentStack.addArrangedSubview(makeSummaryHeader())
        contentStack.addArrangedSubview(newPatientButton)
        contentStack.addArrangedSubview(communicationActionsStack)
        contentStack.addArrangedSubview(messageLabel)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -24)
        ])
    }

    private func makeSummaryHeader() -> UIView {
        let titleStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        titleStack.axis = .vertical
        titleStack.spacing = 2

        let row = UIStackView(arrangedSubviews: [titleStack, countBadge])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10

        countBadge.setContentCompressionResistancePriority(.required, for: .horizontal)
        countBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 112).isActive = true
        countBadge.heightAnchor.constraint(equalToConstant: 26).isActive = true

        return row
    }

    private func loadDashboard(showLoadingMessage: Bool = false) {
        guard !isLoadingDashboard else {
            needsDashboardReload = true
            return
        }
        isLoadingDashboard = true
        needsDashboardReload = false
        if showLoadingMessage {
            showMessage("Loading dashboard...")
        }

        Task { [weak self] in
            do {
                let dashboard = try await StatCommAPI.shared.fetchDashboard()
                await MainActor.run {
                    self?.isLoadingDashboard = false
                    self?.refreshControl.endRefreshing()
                    self?.render(dashboard)
                    self?.checkPendingCommunicationRequests()
                    self?.runPendingDashboardReloadIfNeeded()
                }
            } catch {
                if self?.shouldReauthenticate(for: error) == true {
                    await MainActor.run {
                        self?.forceLogin()
                    }
                    return
                }

                AppDiagnostics.error("Dashboard load failed", error: error, context: [
                    "screen": "dashboard",
                    "action": "load"
                ])
                await MainActor.run {
                    self?.isLoadingDashboard = false
                    self?.refreshControl.endRefreshing()
                    self?.titleLabel.text = "Dashboard"
                    self?.subtitleLabel.text = "We couldn't load the latest dashboard yet."
                    self?.countBadge.text = "Offline"
                    self?.clearDashboardItems()
                    self?.showMessage("Unable to load the dashboard. Pull down to try again.")
                    self?.runPendingDashboardReloadIfNeeded()
                }
            }
        }
    }

    private func runPendingDashboardReloadIfNeeded() {
        guard needsDashboardReload else { return }
        loadDashboard()
    }

    private func checkPendingCommunicationRequests() {
        guard CommunicationRequestCoordinator.shared.pendingRequest == nil else { return }

        Task { [weak self] in
            do {
                let requests = try await StatCommAPI.shared.fetchPendingCommunicationRequests()
                await MainActor.run {
                    guard self != nil,
                          CommunicationRequestCoordinator.shared.pendingRequest == nil else { return }
                    guard let request = requests.first else { return }
                    CommunicationRequestCoordinator.shared.receive(PendingCommunicationRequest(
                        id: request.id,
                        type: request.type,
                        patientId: request.patientId,
                        requiresAnswer: request.requiresAnswer
                    ))
                }
            } catch {
                return
            }
        }
    }

    private func shouldReauthenticate(for error: Error) -> Bool {
        if case let StatCommAPIError.httpError(status, _) = error {
            return status == 401 || status == 403
        }

        return false
    }

    private func forceLogin() {
        SecureStore.clearSession()
        Task {
            await RadioService.shared.disconnect()
        }
        view.window?.rootViewController = UINavigationController(rootViewController: LoginViewController())
    }

    private func configureRealtime() {
        realtimeClient.onConnected = { [weak self] in
            self?.loadDashboard()
        }
        realtimeClient.onPatientUpdated = { [weak self] in
            self?.loadDashboard()
        }
        realtimeClient.onRoomUpdated = { [weak self] in
            self?.loadDashboard()
        }
    }

    private func startDashboardRefreshTimer() {
        stopDashboardRefreshTimer()
        dashboardRefreshTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.view.window != nil else { return }
                self.realtimeClient.connect()
                self.loadDashboard()
            }
        }
    }

    private func stopDashboardRefreshTimer() {
        dashboardRefreshTimer?.invalidate()
        dashboardRefreshTimer = nil
    }

    private func configureAppLifecycleObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func appDidBecomeActive() {
        realtimeClient.connect()
        startDashboardRefreshTimer()
        loadDashboard()
    }

    @objc private func refreshDashboardPulled() {
        realtimeClient.connect()
        loadDashboard()
    }

    private func render(_ dashboard: DashboardResponse) {
        titleLabel.text = dashboard.title
        subtitleLabel.text = dashboard.subtitle
        if let requestId = dashboard.activeConsultRequestId,
           recentlyCancelledConsultRequestIds.contains(requestId) {
            hasActiveConsult = false
            activeConsultRequestId = nil
            activeConsultPatientId = nil
        } else {
            hasActiveConsult = dashboard.hasActiveConsult
            activeConsultRequestId = dashboard.activeConsultRequestId
            activeConsultPatientId = dashboard.activeConsultPatientId
            if !dashboard.hasActiveConsult {
                recentlyCancelledConsultRequestIds.removeAll()
            }
        }
        newPatientButton.isHidden = !canCreatePatients
        communicationActionsStack.isHidden = !canRequestCommunication
        updateCommunicationActionButtons()
        clearDashboardItems()

        if dashboard.mode == "system" || dashboard.mode == "state" {
            renderAdminDashboard(dashboard)
            return
        }

        if dashboard.mode == "rooms" || !dashboard.rooms.isEmpty {
            renderRooms(dashboard)
            return
        }

        countBadge.text = "\(dashboard.count) \(dashboard.count == 1 ? "patient" : "patients")"
        EMSLocationUpdateManager.shared.updateActivePatientState(dashboard.count > 0)
        if dashboard.patients.isEmpty {
            showMessage("No active reports right now.")
            return
        }

        messageLabel.isHidden = true
        dashboard.patients.forEach { patient in
            let card = PatientDashboardCard(patient: patient)
            card.onTap = { [weak self] in
                self?.openPatient(patient.id)
            }
            card.onAcknowledge = { [weak self] in
                self?.acknowledge(patientId: patient.id)
            }
            contentStack.addArrangedSubview(card)
        }
    }

    private func acknowledge(patientId: Int) {
        Task { [weak self] in
            do {
                _ = try await StatCommAPI.shared.acknowledgePatient(id: patientId)
                await MainActor.run {
                    self?.loadDashboard()
                }
            } catch {
                AppDiagnostics.error("Patient acknowledgement failed", error: error, context: [
                    "screen": "dashboard",
                    "action": "acknowledge",
                    "patient_id": "\(patientId)"
                ])
                await MainActor.run {
                    self?.presentSimpleAlert(title: "Unable to Acknowledge", message: "The patient could not be acknowledged right now.")
                }
            }
        }
    }

    private func renderAdminDashboard(_ dashboard: DashboardResponse) {
        newPatientButton.isHidden = true
        communicationActionsStack.isHidden = true
        EMSLocationUpdateManager.shared.updateActivePatientState(false)

        let countLabel = dashboard.mode == "system" ? "active app users" : "active patients"
        countBadge.text = "\(dashboard.count) \(countLabel)"

        if dashboard.adminMetrics.isEmpty && dashboard.adminSections.isEmpty {
            showMessage("No administrative dashboard data available.")
            return
        }

        messageLabel.isHidden = true
        if !dashboard.adminMetrics.isEmpty {
            contentStack.addArrangedSubview(AdminMetricGridView(metrics: dashboard.adminMetrics))
        }
        dashboard.adminSections.forEach { section in
            contentStack.addArrangedSubview(AdminSectionView(section: section))
        }
    }

    private func renderRooms(_ dashboard: DashboardResponse) {
        housekeepingStatuses = dashboard.statuses ?? [
            BedBoardStatusOption(label: "Clean", value: .string("Clean")),
            BedBoardStatusOption(label: "Dirty", value: .string("Dirty")),
            BedBoardStatusOption(label: "Decon", value: .string("Decon")),
            BedBoardStatusOption(label: "In Process", value: .string("In Process"))
        ]
        countBadge.text = "\(dashboard.count) \(dashboard.count == 1 ? "room" : "rooms")"
        EMSLocationUpdateManager.shared.updateActivePatientState(false)
        newPatientButton.isHidden = true
        communicationActionsStack.isHidden = true

        let attentionRooms = dashboard.rooms.filter { room in
            room.needsAttention || ["dirty", "decon"].contains(room.status.lowercased())
        }

        guard !attentionRooms.isEmpty else {
            showMessage("No dirty or decon rooms need attention right now.")
            return
        }

        messageLabel.isHidden = true
        attentionRooms.forEach { room in
            let card = HousekeepingAttentionCard(room: room)
            card.onTap = { [weak self] in
                self?.edit(room: room)
            }
            contentStack.addArrangedSubview(card)
        }
    }

    private func openPatient(_ patientId: Int) {
        guard
            let tabBarController,
            let viewControllers = tabBarController.viewControllers,
            viewControllers.indices.contains(1),
            let navigationController = viewControllers[1] as? UINavigationController
        else { return }

        tabBarController.selectedIndex = 1
        navigationController.popToRootViewController(animated: false)

        if let patientsViewController = navigationController.viewControllers.first as? PatientsViewController {
            patientsViewController.showPatient(id: patientId)
        }
    }

    private func clearDashboardItems() {
        contentStack.arrangedSubviews
            .filter { $0 is PatientDashboardCard || $0 is HousekeepingAttentionCard || $0 is HousekeepingRoomSectionView || $0 is AdminMetricGridView || $0 is AdminSectionView }
            .forEach { view in
                contentStack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
    }

    private func showMessage(_ message: String) {
        clearDashboardItems()
        messageLabel.text = message
        messageLabel.isHidden = false
    }

    private func edit(room: HousekeepingRoom) {
        let alert = UIAlertController(title: room.name, message: "Update room status", preferredStyle: .actionSheet)
        housekeepingStatuses.forEach { option in
            alert.addAction(UIAlertAction(title: option.label, style: .default) { [weak self] _ in
                self?.update(room: room, status: option.value.displayText)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func update(room: HousekeepingRoom, status: String) {
        Task { [weak self] in
            do {
                let dashboard = try await StatCommAPI.shared.updateHousekeepingRoom(roomId: room.id, status: status)
                await MainActor.run {
                    self?.render(dashboard)
                }
            } catch {
                await MainActor.run {
                    let alert = UIAlertController(title: "Unable to Update", message: "That room status could not be changed right now.", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    self?.present(alert, animated: true)
                }
            }
        }
    }

    private var canCreatePatients: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return [
            "nurse",
            "nurse administrator",
            "nursing administrator",
            "paramedic",
            "paramedic administrator"
        ].contains(role)
    }

    private var canRequestCommunication: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return role == "paramedic" || role == "paramedic administrator"
    }

    private func updateCommunicationActionButtons() {
        guard canRequestCommunication else { return }

        consultButton.isEnabled = !isCommunicationRequestInFlight && (!hasActiveConsult || activeConsultRequestId != nil)
        consultButton.alpha = consultButton.isEnabled ? 1 : 0.62
        consultButton.backgroundColor = hasActiveConsult ? AppTheme.danger : AppTheme.primary
        consultButton.setTitle(hasActiveConsult ? "Cancel Consult" : "Consult", for: .normal)

        let cooldownRemaining = VerbalReportCooldown.remainingSeconds
        let isVerbalReportCoolingDown = cooldownRemaining > 0
        verbalReportButton.isEnabled = !isCommunicationRequestInFlight && !isVerbalReportCoolingDown
        verbalReportButton.alpha = verbalReportButton.isEnabled ? 1 : 0.62
        verbalReportButton.setTitle(isVerbalReportCoolingDown ? "Wait \(cooldownRemaining)s" : "Verbal Report", for: .normal)
        verbalReportButton.setTitleColor(isVerbalReportCoolingDown ? AppTheme.mutedText : AppTheme.primary, for: .normal)
        verbalReportButton.layer.borderColor = (isVerbalReportCoolingDown ? AppTheme.mutedText : AppTheme.primary).withAlphaComponent(0.38).cgColor
        startVerbalReportCooldownTimerIfNeeded()
    }

    private func startVerbalReportCooldownTimerIfNeeded() {
        guard VerbalReportCooldown.isActive else {
            stopVerbalReportCooldownTimer()
            return
        }

        guard verbalReportCooldownTimer == nil else { return }
        verbalReportCooldownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }

            self.updateCommunicationActionButtons()
        }
    }

    private func stopVerbalReportCooldownTimer() {
        verbalReportCooldownTimer?.invalidate()
        verbalReportCooldownTimer = nil
    }

    @objc private func newPatientTapped() {
        let newPatient = NewPatientViewController()
        newPatient.onPatientCreated = { [weak self] patientId in
            self?.loadDashboard()
            self?.openPatient(patientId)
        }
        present(UINavigationController(rootViewController: newPatient), animated: true)
    }

    @objc private func consultTapped() {
        if hasActiveConsult {
            confirmCancelConsult()
            return
        }

        chooseHospital(title: "Consult Hospital") { [weak self] hospital in
            self?.sendCommunicationRequest(kind: .consult, hospital: hospital)
        }
    }

    private func confirmCancelConsult() {
        guard let requestId = activeConsultRequestId else {
            if let patientId = activeConsultPatientId {
                openPatient(patientId)
            }
            return
        }

        let alert = UIAlertController(
            title: "Cancel Consult?",
            message: "The hospital team will be notified that EMS cancelled the consult.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Keep Consult", style: .cancel))
        alert.addAction(UIAlertAction(title: "Cancel Consult", style: .destructive) { [weak self] _ in
            self?.cancelConsult(requestId: requestId)
        })
        present(alert, animated: true)
    }

    private func cancelConsult(requestId: Int) {
        guard !isCommunicationRequestInFlight else { return }

        isCommunicationRequestInFlight = true
        updateCommunicationActionButtons()

        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.cancelCommunicationRequest(id: requestId)
                await RadioService.shared.disconnect()
                await MainActor.run {
                    self?.recentlyCancelledConsultRequestIds.insert(response.communicationRequestId ?? requestId)
                    self?.isCommunicationRequestInFlight = false
                    self?.hasActiveConsult = false
                    self?.activeConsultRequestId = nil
                    self?.activeConsultPatientId = nil
                    self?.updateCommunicationActionButtons()
                    self?.loadDashboard()
                    self?.presentSimpleAlert(title: "Consult Cancelled", message: "The hospital team has been notified.")
                }
            } catch {
                AppDiagnostics.error("Consult cancellation failed", error: error, context: [
                    "screen": "dashboard",
                    "action": "consult_cancel"
                ])
                await MainActor.run {
                    self?.isCommunicationRequestInFlight = false
                    self?.updateCommunicationActionButtons()
                    self?.presentSimpleAlert(title: "Cancel Failed", message: "Please try again in a moment.")
                }
            }
        }
    }

    @objc private func verbalReportTapped() {
        guard !VerbalReportCooldown.isActive else {
            updateCommunicationActionButtons()
            return
        }

        chooseHospital(title: "Verbal Report Hospital") { [weak self] hospital in
            self?.sendCommunicationRequest(kind: .verbalReport, hospital: hospital)
        }
    }

    private func chooseHospital(title: String, completion: @escaping (PatientCreateHospital) -> Void) {
        isCommunicationRequestInFlight = true
        updateCommunicationActionButtons()

        Task { [weak self] in
            do {
                let options = try await StatCommAPI.shared.fetchPatientCreateOptions()
                await MainActor.run {
                    self?.isCommunicationRequestInFlight = false
                    self?.updateCommunicationActionButtons()
                    self?.presentHospitalPicker(title: title, hospitals: options.teams.hospitals, completion: completion)
                }
            } catch {
                await MainActor.run {
                    self?.isCommunicationRequestInFlight = false
                    self?.updateCommunicationActionButtons()
                    self?.presentSimpleAlert(title: "Unable to Load Hospitals", message: "Please try again in a moment.")
                }
            }
        }
    }

    private func presentHospitalPicker(title: String, hospitals: [PatientCreateHospital], completion: @escaping (PatientCreateHospital) -> Void) {
        guard !hospitals.isEmpty else {
            presentSimpleAlert(title: "No Hospitals Available", message: "Your account does not have a receiving hospital available right now.")
            return
        }

        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        hospitals.forEach { hospital in
            alert.addAction(UIAlertAction(title: hospital.name, style: .default) { _ in
                completion(hospital)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private enum CommunicationKind {
        case consult
        case verbalReport
    }

    private func sendCommunicationRequest(kind: CommunicationKind, hospital: PatientCreateHospital) {
        guard !isCommunicationRequestInFlight else { return }

        if kind == .verbalReport {
            VerbalReportCooldown.start()
            startVerbalReportCooldownTimerIfNeeded()
        }
        isCommunicationRequestInFlight = true
        updateCommunicationActionButtons()

        Task { [weak self] in
            do {
                let response: CommunicationRequestResponse
                switch kind {
                case .consult:
                    response = try await StatCommAPI.shared.requestConsult(receiveTeamId: hospital.id)
                case .verbalReport:
                    response = try await StatCommAPI.shared.requestVerbalReport(receiveTeamId: hospital.id)
                }

                if let channel = response.channel {
                    await RadioService.shared.connect(to: channel)
                } else {
                    AppDiagnostics.warning("Communication request returned no radio channel", context: [
                        "screen": "dashboard",
                        "action": kind == .consult ? "consult_request" : "verbal_report_request",
                        "hospital_id": String(hospital.id)
                    ])
                }

                await MainActor.run {
                    self?.isCommunicationRequestInFlight = false
                    if kind == .consult {
                        self?.hasActiveConsult = true
                        self?.activeConsultRequestId = response.communicationRequestId
                        self?.activeConsultPatientId = response.patientId
                    }
                    self?.updateCommunicationActionButtons()
                    self?.loadDashboard()
                    self?.presentSimpleAlert(
                        title: kind == .consult ? "Consult Requested" : "Verbal Report Requested",
                        message: response.message ?? "The receiving team has been notified."
                    )
                    if kind == .consult, let patientId = response.patientId {
                        self?.openPatient(patientId)
                    }
                }
            } catch {
                if case StatCommAPIError.httpError(429, _) = error, kind == .verbalReport {
                    AppDiagnostics.warning("Verbal report request cooldown active", context: [
                        "screen": "dashboard",
                        "action": "verbal_report_request",
                        "hospital_id": String(hospital.id)
                    ])
                } else {
                    AppDiagnostics.error("Communication request failed", error: error, context: [
                        "screen": "dashboard",
                        "action": kind == .consult ? "consult_request" : "verbal_report_request",
                        "hospital_id": String(hospital.id)
                    ])
                }
                await MainActor.run {
                    self?.isCommunicationRequestInFlight = false
                    self?.updateCommunicationActionButtons()
                    self?.presentSimpleAlert(title: "Request Failed", message: self?.communicationRequestFailureMessage(for: error) ?? "Please check the required information and try again.")
                }
            }
        }
    }

    private func communicationRequestFailureMessage(for error: Error) -> String {
        if case let StatCommAPIError.httpError(_, message) = error {
            return message
        }

        return "Please check the required information and try again."
    }

    private func presentSimpleAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

}

private final class AdminMetricGridView: UIView {
    init(metrics: [DashboardAdminMetric]) {
        super.init(frame: .zero)
        backgroundColor = .clear

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        stride(from: 0, to: metrics.count, by: 2).forEach { index in
            let row = UIStackView(arrangedSubviews: [
                AdminMetricCard(metric: metrics[index]),
                index + 1 < metrics.count ? AdminMetricCard(metric: metrics[index + 1]) : UIView()
            ])
            row.axis = .horizontal
            row.spacing = 8
            row.distribution = .fillEqually
            stack.addArrangedSubview(row)
        }

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class AdminMetricCard: UIView {
    init(metric: DashboardAdminMetric) {
        super.init(frame: .zero)
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor

        let label = UILabel()
        label.text = metric.label
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 10, weight: .heavy)
        label.numberOfLines = 2

        let value = UILabel()
        value.text = metric.value
        value.textColor = AppTheme.darkText
        value.font = .systemFont(ofSize: 26, weight: .black)
        value.adjustsFontSizeToFitWidth = true
        value.minimumScaleFactor = 0.65

        let detail = UILabel()
        detail.text = metric.detail
        detail.textColor = AppTheme.secondaryText
        detail.font = .systemFont(ofSize: 11, weight: .semibold)
        detail.numberOfLines = 2

        let stack = UIStackView(arrangedSubviews: [label, value, detail])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 112)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class AdminSectionView: UIView {
    init(section: DashboardAdminSection) {
        super.init(frame: .zero)
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor

        let title = UILabel()
        title.text = section.title
        title.textColor = AppTheme.darkText
        title.font = .systemFont(ofSize: 15, weight: .black)
        title.numberOfLines = 2

        let header = UIStackView(arrangedSubviews: [title, UIView()])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8

        if let badge = section.badge, !badge.isEmpty {
            let badgeLabel = PaddedLabel(horizontalInset: 8, verticalInset: 4)
            badgeLabel.text = badge
            badgeLabel.textColor = AppTheme.primary
            badgeLabel.backgroundColor = AppTheme.primary.withAlphaComponent(0.10)
            badgeLabel.font = .systemFont(ofSize: 10, weight: .heavy)
            badgeLabel.layer.cornerRadius = 10
            badgeLabel.layer.masksToBounds = true
            header.addArrangedSubview(badgeLabel)
        }

        let stack = UIStackView(arrangedSubviews: [header])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false

        if section.items.isEmpty {
            let empty = UILabel()
            empty.text = "No data available."
            empty.textColor = AppTheme.secondaryText
            empty.font = .systemFont(ofSize: 13, weight: .semibold)
            stack.addArrangedSubview(empty)
        } else {
            section.items.forEach { item in
                stack.addArrangedSubview(AdminRowView(item: item))
            }
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class AdminRowView: UIView {
    init(item: DashboardAdminItem) {
        super.init(frame: .zero)

        let title = UILabel()
        title.text = item.title
        title.textColor = AppTheme.darkText
        title.font = .systemFont(ofSize: 13, weight: .heavy)
        title.numberOfLines = 2

        let subtitle = UILabel()
        subtitle.text = item.subtitle
        subtitle.textColor = AppTheme.secondaryText
        subtitle.font = .systemFont(ofSize: 11, weight: .semibold)
        subtitle.numberOfLines = 3

        let textStack = UIStackView(arrangedSubviews: [title, subtitle])
        textStack.axis = .vertical
        textStack.spacing = 2

        let row = UIStackView(arrangedSubviews: [textStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false

        if let badge = item.badge, !badge.isEmpty {
            let badgeLabel = PaddedLabel(horizontalInset: 8, verticalInset: 4)
            badgeLabel.text = badge
            badgeLabel.textColor = AppTheme.darkText
            badgeLabel.backgroundColor = UIColor(red: 0.94, green: 0.96, blue: 0.98, alpha: 1)
            badgeLabel.font = .systemFont(ofSize: 10, weight: .heavy)
            badgeLabel.layer.cornerRadius = 10
            badgeLabel.layer.masksToBounds = true
            row.addArrangedSubview(badgeLabel)
        }

        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private func formatRoomElapsedTime(since statusStartedAt: TimeInterval) -> String {
    let elapsed = max(0, Int(Date().timeIntervalSince1970 - statusStartedAt))
    let days = elapsed / 86_400
    let hours = (elapsed % 86_400) / 3_600
    let minutes = (elapsed % 3_600) / 60
    let seconds = elapsed % 60

    if days > 0 {
        return "\(days)d \(hours)h"
    }

    if hours > 0 {
        return "\(hours)h \(minutes)m"
    }

    if minutes > 0 {
        return "\(minutes)m \(seconds)s"
    }

    return "\(seconds)s"
}

private final class HousekeepingAttentionCard: UIView {
    var onTap: (() -> Void)?
    private let room: HousekeepingRoom
    private let detailLabel = UILabel()
    private var timer: Timer?

    init(room: HousekeepingRoom) {
        self.room = room
        super.init(frame: .zero)
        configureView()
        configureLayout()
        startTimerIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    private func configureView() {
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.06
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 5)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(cardTapped)))
        isUserInteractionEnabled = true
    }

    private func configureLayout() {
        let statusView = makeStatusView()
        let mainStack = makeMainStack()
        let actionStack = makeActionStack()

        let row = UIStackView(arrangedSubviews: [statusView, mainStack, actionStack])
        row.axis = .horizontal
        row.alignment = .fill
        row.spacing = 9
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            statusView.widthAnchor.constraint(equalToConstant: 64),
            actionStack.widthAnchor.constraint(equalToConstant: 86),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    private func makeStatusView() -> UIView {
        let label = UILabel()
        label.text = room.status
        label.textColor = statusTextColor
        label.font = .systemFont(ofSize: 12, weight: .black)
        label.textAlignment = .center
        label.numberOfLines = 2
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.72
        label.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.backgroundColor = statusBackground
        container.layer.cornerRadius = 8
        container.layer.borderWidth = 1
        container.layer.borderColor = statusTextColor.withAlphaComponent(0.24).cgColor
        container.addSubview(label)

        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(greaterThanOrEqualToConstant: 84),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])

        return container
    }

    private func makeMainStack() -> UIStackView {
        let roomLabel = UILabel()
        roomLabel.text = room.name
        roomLabel.textColor = AppTheme.darkText
        roomLabel.font = .systemFont(ofSize: 17, weight: .heavy)
        roomLabel.lineBreakMode = .byTruncatingTail

        let zoneLabel = UILabel()
        zoneLabel.text = room.zone
        zoneLabel.textColor = AppTheme.secondaryText
        zoneLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        zoneLabel.lineBreakMode = .byTruncatingTail

        detailLabel.text = detailText
        detailLabel.textColor = UIColor(red: 0.20, green: 0.25, blue: 0.32, alpha: 1)
        detailLabel.font = .systemFont(ofSize: 12, weight: .regular)
        detailLabel.numberOfLines = 2

        let stack = UIStackView(arrangedSubviews: [roomLabel, zoneLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 5
        return stack
    }

    private func makeActionStack() -> UIStackView {
        let attentionLabel = UILabel()
        attentionLabel.text = "Needs Attention"
        attentionLabel.textColor = AppTheme.danger
        attentionLabel.textAlignment = .center
        attentionLabel.font = .systemFont(ofSize: 11, weight: .heavy)
        attentionLabel.numberOfLines = 2

        let updateButton = UIButton(type: .system)
        updateButton.configuration = nil
        updateButton.setTitle("Update", for: .normal)
        updateButton.setTitleColor(.white, for: .normal)
        updateButton.titleLabel?.font = .systemFont(ofSize: 11, weight: .heavy)
        updateButton.backgroundColor = AppTheme.primary
        updateButton.layer.cornerRadius = 6
        updateButton.isUserInteractionEnabled = false
        updateButton.heightAnchor.constraint(equalToConstant: 30).isActive = true

        let stack = UIStackView(arrangedSubviews: [attentionLabel, updateButton])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7
        return stack
    }

    @objc private func cardTapped() {
        onTap?()
    }

    private func startTimerIfNeeded() {
        guard room.statusStartedAt != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.detailLabel.text = self?.detailText
        }
    }

    private var detailText: String {
        if let statusStartedAt = room.statusStartedAt {
            return "Waiting \(formatRoomElapsedTime(since: statusStartedAt))"
        }

        return room.detail ?? "Tap to update room status."
    }

    private var normalizedStatus: String {
        room.status.lowercased()
    }

    private var statusBackground: UIColor {
        normalizedStatus == "decon"
            ? UIColor(red: 0.953, green: 0.812, blue: 0.831, alpha: 1)
            : UIColor(red: 0.969, green: 0.839, blue: 0.855, alpha: 1)
    }

    private var statusTextColor: UIColor {
        UIColor(red: 0.518, green: 0.126, blue: 0.161, alpha: 1)
    }
}

private final class HousekeepingRoomSectionView: UIView {
    private let title: String
    private let rooms: [HousekeepingRoom]
    private let color: UIColor
    private let action: (HousekeepingRoom) -> Void

    init(title: String, rooms: [HousekeepingRoom], color: UIColor, action: @escaping (HousekeepingRoom) -> Void) {
        self.title = title
        self.rooms = rooms
        self.color = color
        self.action = action
        super.init(frame: .zero)
        configureView()
        configureLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureView() {
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
    }

    private func configureLayout() {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.textColor = color.headerTextColor
        titleLabel.font = .systemFont(ofSize: 13, weight: .black)
        titleLabel.numberOfLines = 1

        let header = UIView()
        header.backgroundColor = color.softenedForHeader
        header.layer.cornerRadius = 6
        header.layer.borderWidth = 1
        header.layer.borderColor = color.mixed(with: .black, amount: 0.12).withAlphaComponent(0.35).cgColor
        header.addSubview(titleLabel)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 2

        stride(from: 0, to: rooms.count, by: 2).forEach { index in
            let first = HousekeepingRoomTileView(room: rooms[index], action: action)
            let second = index + 1 < rooms.count
                ? HousekeepingRoomTileView(room: rooms[index + 1], action: action)
                : UIView()

            let row = UIStackView(arrangedSubviews: [first, second])
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 2
            grid.addArrangedSubview(row)
        }

        let stack = UIStackView(arrangedSubviews: [header, grid])
        stack.axis = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10),
            titleLabel.topAnchor.constraint(equalTo: header.topAnchor, constant: 6),
            titleLabel.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
    }
}

private final class HousekeepingRoomTileView: UIView {
    private let room: HousekeepingRoom
    private let action: (HousekeepingRoom) -> Void
    private let detailLabel = UILabel()
    private var timer: Timer?

    init(room: HousekeepingRoom, action: @escaping (HousekeepingRoom) -> Void) {
        self.room = room
        self.action = action
        super.init(frame: .zero)
        configureView()
        configureLayout()
        startTimerIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    private func configureView() {
        backgroundColor = statusBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = statusTextColor.withAlphaComponent(0.24).cgColor
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tileTapped)))
        isUserInteractionEnabled = true
    }

    private func configureLayout() {
        let nameLabel = UILabel()
        nameLabel.text = room.name
        nameLabel.textColor = statusTextColor
        nameLabel.font = .systemFont(ofSize: 15, weight: .black)
        nameLabel.numberOfLines = 1
        nameLabel.adjustsFontSizeToFitWidth = true
        nameLabel.minimumScaleFactor = 0.78

        let statusLabel = UILabel()
        statusLabel.text = room.status
        statusLabel.textColor = statusTextColor
        statusLabel.font = .systemFont(ofSize: 11, weight: .heavy)
        statusLabel.numberOfLines = 1

        detailLabel.text = detailText
        detailLabel.textColor = statusTextColor.withAlphaComponent(0.78)
        detailLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        detailLabel.numberOfLines = 1
        detailLabel.isHidden = detailText == nil

        let stack = UIStackView(arrangedSubviews: [nameLabel, statusLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7)
        ])
    }

    @objc private func tileTapped() {
        action(room)
    }

    private func startTimerIfNeeded() {
        guard room.statusStartedAt != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.detailLabel.text = self?.detailText
            self?.detailLabel.isHidden = self?.detailText == nil
        }
    }

    private var detailText: String? {
        if let statusStartedAt = room.statusStartedAt {
            return formatRoomElapsedTime(since: statusStartedAt)
        }

        return room.detail
    }

    private var normalizedStatus: String {
        room.status.lowercased()
    }

    private var statusBackground: UIColor {
        switch normalizedStatus {
        case "clean":
            return UIColor(red: 0.875, green: 0.953, blue: 0.894, alpha: 1)
        case "dirty":
            return UIColor(red: 0.969, green: 0.839, blue: 0.855, alpha: 1)
        case "decon":
            return UIColor(red: 0.953, green: 0.812, blue: 0.831, alpha: 1)
        case "in process":
            return UIColor(red: 1.000, green: 0.941, blue: 0.780, alpha: 1)
        default:
            return UIColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 1)
        }
    }

    private var statusTextColor: UIColor {
        switch normalizedStatus {
        case "clean":
            return UIColor(red: 0.125, green: 0.361, blue: 0.220, alpha: 1)
        case "dirty", "decon":
            return UIColor(red: 0.518, green: 0.126, blue: 0.161, alpha: 1)
        case "in process":
            return UIColor(red: 0.478, green: 0.353, blue: 0.000, alpha: 1)
        default:
            return AppTheme.secondaryText
        }
    }
}

private final class PatientDashboardCard: UIView {
    var onTap: (() -> Void)?
    var onAcknowledge: (() -> Void)?
    private let patient: DashboardPatient

    init(patient: DashboardPatient) {
        self.patient = patient
        super.init(frame: .zero)
        configureView()
        configureLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureView() {
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.06
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 5)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(cardTapped)))
        isUserInteractionEnabled = true
    }

    @objc private func cardTapped() {
        onTap?()
    }

    private func configureLayout() {
        let priorityView = makePriorityView()
        let mainStack = makeMainStack()
        let actionStack = makeActionStack()

        let topRow = UIStackView(arrangedSubviews: [priorityView, mainStack, actionStack])
        topRow.axis = .horizontal
        topRow.alignment = .fill
        topRow.spacing = 9

        let bodyStack = UIStackView(arrangedSubviews: [topRow, makeNarrativeLabel(), makeVitalsGrid()])
        bodyStack.axis = .vertical
        bodyStack.spacing = 8
        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bodyStack)

        NSLayoutConstraint.activate([
            priorityView.widthAnchor.constraint(equalToConstant: 44),
            actionStack.widthAnchor.constraint(equalToConstant: 92),
            bodyStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            bodyStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            bodyStack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            bodyStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    private func makePriorityView() -> UIView {
        let label = UILabel()
        label.text = "\(patient.priority)"
        label.textAlignment = .center
        label.textColor = patient.priority == 2 ? AppTheme.darkText : .white
        label.font = .systemFont(ofSize: 20, weight: .black)
        label.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.backgroundColor = priorityColor
        container.layer.cornerRadius = 8
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(greaterThanOrEqualToConstant: 84),
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor, constant: 3),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -3)
        ])

        return container
    }

    private var priorityColor: UIColor {
        switch patient.priority {
        case 1: return AppTheme.danger
        case 2: return AppTheme.warning
        case 3: return AppTheme.success
        default: return .systemGray
        }
    }

    private func makeMainStack() -> UIStackView {
        let complaintLabel = UILabel()
        complaintLabel.text = patient.complaint
        complaintLabel.textColor = AppTheme.darkText
        complaintLabel.font = .systemFont(ofSize: 15, weight: .heavy)
        complaintLabel.lineBreakMode = .byTruncatingTail

        let unitLabel = UILabel()
        unitLabel.text = patient.teamUnit
        unitLabel.textColor = AppTheme.secondaryText
        unitLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        unitLabel.lineBreakMode = .byTruncatingTail

        let typeLabel = UILabel()
        typeLabel.text = patient.transportType
        typeLabel.textColor = AppTheme.secondaryText
        typeLabel.font = .systemFont(ofSize: 11, weight: .regular)
        typeLabel.lineBreakMode = .byTruncatingTail

        let statusButton = UIButton(type: .system)
        statusButton.configuration = nil
        statusButton.setTitle(patient.status, for: .normal)
        statusButton.setTitleColor(UIColor(red: 0.09, green: 0.44, blue: 0.58, alpha: 1), for: .normal)
        statusButton.titleLabel?.font = .systemFont(ofSize: 11, weight: .bold)
        statusButton.contentHorizontalAlignment = .leading
        statusButton.isUserInteractionEnabled = false

        let stack = UIStackView(arrangedSubviews: [complaintLabel, unitLabel, typeLabel, statusButton])
        stack.axis = .vertical
        stack.spacing = 3
        return stack
    }

    private func makeAlertStack() -> UIStackView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 5
        stack.alignment = .leading

        patient.alerts.forEach { alert in
            let pill = PaddedLabel(horizontalInset: 5, verticalInset: 2)
            pill.text = alert
            pill.textColor = .white
            pill.font = .systemFont(ofSize: 9, weight: .black)
            pill.textAlignment = .center
            pill.backgroundColor = AppTheme.danger
            pill.layer.cornerRadius = 8
            pill.layer.masksToBounds = true
            pill.heightAnchor.constraint(equalToConstant: 17).isActive = true
            stack.addArrangedSubview(pill)
        }

        return stack
    }

    private func makeNarrativeLabel() -> UILabel {
        let label = UILabel()
        label.text = patient.narrative
        label.textColor = UIColor(red: 0.20, green: 0.25, blue: 0.32, alpha: 1)
        label.font = .systemFont(ofSize: 12, weight: .regular)
        label.numberOfLines = 3
        return label
    }

    private func makeVitalsGrid() -> UIStackView {
        let rows = stride(from: 0, to: patient.vitals.count, by: 2).map { index -> UIStackView in
            let first = makeVitalView(label: patient.vitals[index].label, value: patient.vitals[index].value)
            let second = index + 1 < patient.vitals.count
                ? makeVitalView(label: patient.vitals[index + 1].label, value: patient.vitals[index + 1].value)
                : UIView()

            let row = UIStackView(arrangedSubviews: [first, second])
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 6
            return row
        }

        let stack = UIStackView(arrangedSubviews: rows)
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }

    private func makeVitalView(label: String, value: String) -> UIView {
        let labelView = UILabel()
        labelView.text = label
        labelView.textColor = AppTheme.secondaryText
        labelView.font = .systemFont(ofSize: 9, weight: .heavy)

        let valueView = UILabel()
        valueView.text = value
        valueView.textColor = AppTheme.darkText
        valueView.font = .systemFont(ofSize: 12, weight: .heavy)
        valueView.lineBreakMode = .byTruncatingTail

        let stack = UIStackView(arrangedSubviews: [labelView, valueView])
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.backgroundColor = UIColor(red: 0.973, green: 0.980, blue: 0.988, alpha: 1)
        container.layer.cornerRadius = 6
        container.layer.borderWidth = 1
        container.layer.borderColor = UIColor.black.withAlphaComponent(0.06).cgColor
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6)
        ])

        return container
    }

    private func makeActionStack() -> UIStackView {
        let etaLabel = UILabel()
        etaLabel.text = patient.eta
        etaLabel.textColor = AppTheme.danger
        etaLabel.textAlignment = .center
        etaLabel.font = .systemFont(ofSize: 13, weight: .heavy)

        let roomButton = makeSmallButton(
            title: patient.room,
            color: patient.roomAssigned ? AppTheme.success : AppTheme.warning,
            textColor: patient.roomAssigned ? .white : AppTheme.darkText
        )
        let ackButton = canShowAcknowledgeButton
            ? makeSmallButton(title: "Acknowledge", color: AppTheme.danger, textColor: .white)
            : nil
        ackButton?.isUserInteractionEnabled = true
        ackButton?.addTarget(self, action: #selector(acknowledgeTapped), for: .touchUpInside)

        let alerts = makeAlertStack()

        var arrangedSubviews: [UIView] = alerts.arrangedSubviews.isEmpty
            ? [etaLabel, roomButton]
            : [alerts, etaLabel, roomButton]

        if let ackButton {
            arrangedSubviews.append(ackButton)
        }

        let stack = UIStackView(arrangedSubviews: arrangedSubviews)
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 5
        return stack
    }

    private var canShowAcknowledgeButton: Bool {
        guard patient.canAcknowledge else { return false }
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased()
        return role != "er physician" && role != "emergency physician"
    }

    private func makeSmallButton(title: String, color: UIColor, textColor: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.configuration = nil
        button.setTitle(title, for: .normal)
        button.setTitleColor(textColor, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 11, weight: .heavy)
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.backgroundColor = color
        button.layer.cornerRadius = 6
        button.isUserInteractionEnabled = false
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return button
    }

    @objc private func acknowledgeTapped() {
        onAcknowledge?()
    }
}

final class BedBoardViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let messageLabel = UILabel()
    private let hospitalButton = UIButton(type: .system)
    private var response: BedBoardResponse?
    private var isLoading = false
    private var selectedTeamId: Int?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nil
        AppTheme.applyContentBase(to: view)
        AccountMenu.install(on: self)
        configureNavigationAppearance()
        configureViews()
        configureLayout()
        loadBedBoard(showLoading: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadBedBoard()
    }

    private var canEditBeds: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased()
        return response?.canEdit == true || role == "nurse administrator" || role == "nursing administrator"
    }

    private func configureNavigationAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.logoBackground
        appearance.shadowColor = UIColor.black.withAlphaComponent(0.08)
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        hospitalButton.addTarget(self, action: #selector(selectHospitalTapped), for: .touchUpInside)
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -24)
        ])
    }

    private func loadBedBoard(showLoading: Bool = false) {
        guard !isLoading else { return }
        isLoading = true

        if showLoading {
            showMessage("Loading bed board...")
        }

        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.fetchBedBoard(teamId: self?.selectedTeamId)
                await MainActor.run {
                    self?.isLoading = false
                    if self?.selectedTeamId == nil {
                        self?.selectedTeamId = response.selectedTeamId
                    }
                    self?.response = response
                    self?.render()
                }
            } catch {
                await MainActor.run {
                    self?.isLoading = false
                    self?.showMessage("Unable to load the bed board right now.")
                }
            }
        }
    }

    private func render() {
        clearContent()

        guard let response else {
            showMessage("Unable to load the bed board right now.")
            return
        }

        contentStack.addArrangedSubview(makeSummaryHeader(response))

        if response.beds.isEmpty {
            messageLabel.text = "No beds found."
            contentStack.addArrangedSubview(messageLabel)
            return
        }

        let groupedBeds = Dictionary(grouping: response.beds, by: \.group)
        groupedBeds.keys.sorted().forEach { group in
            let beds = groupedBeds[group] ?? []
            contentStack.addArrangedSubview(BedBoardSectionView(
                title: group,
                beds: beds,
                color: UIColor(hex: beds.first?.groupColor) ?? AppTheme.secondaryText,
                canEdit: canEditBeds,
                action: { [weak self] bed in
                    self?.edit(bed: bed)
                }
            ))
        }
    }

    private func makeSummaryHeader(_ response: BedBoardResponse) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = response.title
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 16, weight: .heavy)

        let subtitleLabel = UILabel()
        subtitleLabel.text = canEditBeds ? "\(response.subtitle) Tap a bed to change status." : response.subtitle
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        subtitleLabel.numberOfLines = 0

        configureHospitalButton(for: response)

        let arrangedSubviews: [UIView] = response.hospitals.count > 1
            ? [titleLabel, subtitleLabel, hospitalButton]
            : [titleLabel, subtitleLabel]

        let stack = UIStackView(arrangedSubviews: arrangedSubviews)
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }

    private func configureHospitalButton(for response: BedBoardResponse) {
        let selectedHospital = response.hospitals.first { $0.id == (selectedTeamId ?? response.selectedTeamId) }
        let title = selectedHospital?.name ?? "Select Hospital"

        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.subtitle = selectedHospital?.detailText
        configuration.image = UIImage(systemName: "building.2")
        configuration.imagePadding = 8
        configuration.baseBackgroundColor = AppTheme.primary.withAlphaComponent(0.12)
        configuration.baseForegroundColor = AppTheme.primary
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        hospitalButton.configuration = configuration
        hospitalButton.contentHorizontalAlignment = .leading
    }

    @objc private func selectHospitalTapped() {
        guard let response, response.hospitals.count > 1 else { return }

        let alert = UIAlertController(title: "Bed Board Hospital", message: nil, preferredStyle: .actionSheet)
        response.hospitals.forEach { hospital in
            let title = hospital.detailText.map { "\(hospital.name) - \($0)" } ?? hospital.name
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.selectedTeamId = hospital.id
                self?.loadBedBoard(showLoading: true)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceView = hospitalButton
        alert.popoverPresentationController?.sourceRect = hospitalButton.bounds
        present(alert, animated: true)
    }

    private func edit(bed: BedBoardBed) {
        guard canEditBeds, bed.editable != false, let response else { return }

        let alert = UIAlertController(title: bed.name, message: "Update bed status", preferredStyle: .actionSheet)
        response.statuses.forEach { option in
            alert.addAction(UIAlertAction(title: option.label, style: .default) { [weak self] _ in
                self?.update(bed: bed, status: option.value)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func update(bed: BedBoardBed, status: BedBoardStatusValue) {
        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.updateBedStatus(
                    bedId: bed.id,
                    status: status,
                    teamId: self?.selectedTeamId ?? self?.response?.selectedTeamId
                )
                await MainActor.run {
                    self?.selectedTeamId = response.selectedTeamId ?? self?.selectedTeamId
                    self?.response = response
                    self?.render()
                }
            } catch {
                await MainActor.run {
                    self?.showUpdateError()
                }
            }
        }
    }

    private func showUpdateError() {
        let alert = UIAlertController(title: "Unable to Update", message: "That bed status could not be changed right now.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func clearContent() {
        contentStack.arrangedSubviews.forEach { view in
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func showMessage(_ message: String) {
        clearContent()
        messageLabel.text = message
        contentStack.addArrangedSubview(messageLabel)
    }
}

private final class BedBoardSectionView: UIView {
    private let title: String
    private let beds: [BedBoardBed]
    private let color: UIColor
    private let canEdit: Bool
    private let action: (BedBoardBed) -> Void

    init(title: String, beds: [BedBoardBed], color: UIColor, canEdit: Bool, action: @escaping (BedBoardBed) -> Void) {
        self.title = title
        self.beds = beds
        self.color = color
        self.canEdit = canEdit
        self.action = action
        super.init(frame: .zero)
        configureView()
        configureLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureView() {
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
    }

    private func configureLayout() {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 13, weight: .black)
        titleLabel.numberOfLines = 1

        let header = UIView()
        header.backgroundColor = color.softenedForHeader
        header.layer.cornerRadius = 6
        header.layer.borderWidth = 1
        header.layer.borderColor = color.mixed(with: .black, amount: 0.12).withAlphaComponent(0.35).cgColor
        header.addSubview(titleLabel)
        titleLabel.textColor = color.headerTextColor
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10),
            titleLabel.topAnchor.constraint(equalTo: header.topAnchor, constant: 6),
            titleLabel.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -6)
        ])

        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 2

        stride(from: 0, to: beds.count, by: 3).forEach { index in
            let first = BedTileView(bed: beds[index], canEdit: canEdit, action: action)
            let second = index + 1 < beds.count
                ? BedTileView(bed: beds[index + 1], canEdit: canEdit, action: action)
                : UIView()
            let third = index + 2 < beds.count
                ? BedTileView(bed: beds[index + 2], canEdit: canEdit, action: action)
                : UIView()

            let row = UIStackView(arrangedSubviews: [first, second, third])
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 2
            grid.addArrangedSubview(row)
        }

        let stack = UIStackView(arrangedSubviews: [header, grid])
        stack.axis = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
    }
}

private final class BedTileView: UIView {
    private let bed: BedBoardBed
    private let canEdit: Bool
    private let action: (BedBoardBed) -> Void
    private let detailLabel = UILabel()
    private var timer: Timer?

    init(bed: BedBoardBed, canEdit: Bool, action: @escaping (BedBoardBed) -> Void) {
        self.bed = bed
        self.canEdit = canEdit && bed.editable != false
        self.action = action
        super.init(frame: .zero)
        configureView()
        configureLayout()
        startTimerIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    private func configureView() {
        backgroundColor = statusBackground
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = statusBorder.cgColor
        if canEdit {
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tileTapped)))
            isUserInteractionEnabled = true
        }
    }

    private func configureLayout() {
        let nameLabel = UILabel()
        nameLabel.text = bed.name
        nameLabel.textColor = statusTextColor
        nameLabel.font = .systemFont(ofSize: 15, weight: .black)
        nameLabel.numberOfLines = 1

        let statusLabel = UILabel()
        statusLabel.text = bed.statusLabel
        statusLabel.textColor = statusTextColor
        statusLabel.font = .systemFont(ofSize: 11, weight: .heavy)
        statusLabel.numberOfLines = 1

        detailLabel.text = detailText
        detailLabel.textColor = statusTextColor.withAlphaComponent(0.78)
        detailLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        detailLabel.numberOfLines = 2
        detailLabel.isHidden = detailText == nil

        let stack = UIStackView(arrangedSubviews: [nameLabel, statusLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 62),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7)
        ])
    }

    @objc private func tileTapped() {
        action(bed)
    }

    private func startTimerIfNeeded() {
        guard bed.statusStartedAt != nil, bed.patientSummary == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.detailLabel.text = self?.detailText
            self?.detailLabel.isHidden = self?.detailText == nil
        }
    }

    private var detailText: String? {
        if let patientSummary = bed.patientSummary {
            return patientSummary
        }

        if let statusStartedAt = bed.statusStartedAt {
            return formatRoomElapsedTime(since: statusStartedAt)
        }

        return bed.detail ?? (canEdit ? "Tap to update" : nil)
    }

    private var normalizedStatus: String {
        switch bed.status {
        case .int(let value):
            return String(value)
        case .string(let value):
            return value.lowercased()
        }
    }

    private var statusBackground: UIColor {
        let status = normalizedStatus
        if status == "clean" {
            return UIColor(red: 0.875, green: 0.953, blue: 0.894, alpha: 1)
        }
        if status == "dirty" {
            return UIColor(red: 0.969, green: 0.839, blue: 0.855, alpha: 1)
        }
        if status == "in process" {
            return UIColor(red: 1.000, green: 0.941, blue: 0.780, alpha: 1)
        }
        if status == "occupied" {
            return UIColor(red: 0.847, green: 0.906, blue: 1.000, alpha: 1)
        }
        if status == "dispo" {
            return UIColor(red: 0.906, green: 0.910, blue: 0.918, alpha: 1)
        }
        if status == "decon" {
            return UIColor(red: 0.953, green: 0.812, blue: 0.831, alpha: 1)
        }
        if status == "ambulance" {
            return UIColor(red: 0.851, green: 0.957, blue: 0.984, alpha: 1)
        }
        return UIColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 1)
    }

    private var statusBorder: UIColor {
        statusTextColor.withAlphaComponent(0.24)
    }

    private var statusTextColor: UIColor {
        let status = normalizedStatus
        if status == "clean" {
            return UIColor(red: 0.125, green: 0.361, blue: 0.220, alpha: 1)
        }
        if status == "dirty" || status == "decon" {
            return UIColor(red: 0.518, green: 0.126, blue: 0.161, alpha: 1)
        }
        if status == "in process" {
            return UIColor(red: 0.478, green: 0.353, blue: 0.000, alpha: 1)
        }
        if status == "occupied" {
            return UIColor(red: 0.039, green: 0.302, blue: 0.612, alpha: 1)
        }
        if status == "dispo" {
            return UIColor(red: 0.286, green: 0.318, blue: 0.341, alpha: 1)
        }
        if status == "ambulance" {
            return UIColor(red: 0.020, green: 0.318, blue: 0.376, alpha: 1)
        }
        return AppTheme.secondaryText
    }
}

private extension UIColor {
    convenience init?(hex: String?) {
        guard let hex else { return nil }
        let trimmed = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespacesAndNewlines))
        switch trimmed.lowercased() {
        case "red":
            self.init(red: 0.820, green: 0.188, blue: 0.216, alpha: 1)
            return
        case "orange":
            self.init(red: 0.900, green: 0.424, blue: 0.082, alpha: 1)
            return
        case "yellow":
            self.init(red: 0.910, green: 0.710, blue: 0.090, alpha: 1)
            return
        case "green":
            self.init(red: 0.235, green: 0.576, blue: 0.333, alpha: 1)
            return
        case "blue":
            self.init(red: 0.176, green: 0.431, blue: 0.780, alpha: 1)
            return
        case "purple":
            self.init(red: 0.424, green: 0.294, blue: 0.655, alpha: 1)
            return
        case "black":
            self.init(red: 0.220, green: 0.235, blue: 0.255, alpha: 1)
            return
        case "white":
            self.init(red: 0.825, green: 0.845, blue: 0.875, alpha: 1)
            return
        case "gray", "grey":
            self.init(red: 0.424, green: 0.459, blue: 0.498, alpha: 1)
            return
        default:
            break
        }

        guard trimmed.count == 6, let value = Int(trimmed, radix: 16) else { return nil }

        self.init(
            red: CGFloat((value >> 16) & 0xff) / 255,
            green: CGFloat((value >> 8) & 0xff) / 255,
            blue: CGFloat(value & 0xff) / 255,
            alpha: 1
        )
    }

    func mixed(with color: UIColor, amount: CGFloat) -> UIColor {
        let amount = max(0, min(1, amount))
        var r1: CGFloat = 0
        var g1: CGFloat = 0
        var b1: CGFloat = 0
        var a1: CGFloat = 0
        var r2: CGFloat = 0
        var g2: CGFloat = 0
        var b2: CGFloat = 0
        var a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        color.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)

        return UIColor(
            red: r1 * (1 - amount) + r2 * amount,
            green: g1 * (1 - amount) + g2 * amount,
            blue: b1 * (1 - amount) + b2 * amount,
            alpha: a1 * (1 - amount) + a2 * amount
        )
    }

    var readableTextColor: UIColor {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: nil)
        return UIColor(
            red: max(0, red * 0.45),
            green: max(0, green * 0.45),
            blue: max(0, blue * 0.45),
            alpha: 1
        )
    }

    var softenedForHeader: UIColor {
        mixed(with: .white, amount: 0.52)
    }

    var headerTextColor: UIColor {
        mixed(with: .black, amount: 0.56)
    }
}

final class PaddedLabel: UILabel {
    private let horizontalInset: CGFloat
    private let verticalInset: CGFloat

    init(horizontalInset: CGFloat, verticalInset: CGFloat) {
        self.horizontalInset = horizontalInset
        self.verticalInset = verticalInset
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + horizontalInset * 2,
            height: size.height + verticalInset * 2
        )
    }

    override func drawText(in rect: CGRect) {
        let insets = UIEdgeInsets(
            top: verticalInset,
            left: horizontalInset,
            bottom: verticalInset,
            right: horizontalInset
        )
        super.drawText(in: rect.inset(by: insets))
    }
}

final class PlaceholderTabViewController: UIViewController {
    private let message: String
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()

    init(title: String, message: String) {
        self.message = message
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyBase(to: view)
        AccountMenu.install(on: self)
        configureNavigationAppearance()
        configureViews()
        configureLayout()
    }

    private func configureNavigationAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppTheme.logoBackground
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]

        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        titleLabel.text = title
        titleLabel.textColor = AppTheme.text
        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)

        messageLabel.text = message
        messageLabel.textColor = AppTheme.mutedText
        messageLabel.font = .systemFont(ofSize: 15, weight: .medium)
        messageLabel.numberOfLines = 0
    }

    private func configureLayout() {
        let stack = UIStackView(arrangedSubviews: [titleLabel, messageLabel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28)
        ])
    }
}
