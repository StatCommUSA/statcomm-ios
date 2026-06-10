import MapKit
import PhotosUI
import UIKit

final class PatientsViewController: UIViewController {
    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let messageLabel = UILabel()
    private let realtimeClient = RealtimeClient.shared
    private var patients: [PatientSummary] = []
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nil
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
        configureRealtime()
        loadPatients(showLoading: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        configureRealtime()
        realtimeClient.connect()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        realtimeClient.disconnect()
    }

    func showPatient(id: Int) {
        let detail = PatientDetailViewController(patientId: id)
        navigationController?.pushViewController(detail, animated: true)
    }

    private func configureNavigation() {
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

        navigationController?.navigationBar.standardAppearance = appearance
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.compactAppearance = appearance
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        searchBar.placeholder = "Search complaint, unit, age..."
        searchBar.searchBarStyle = .minimal
        searchBar.tintColor = AppTheme.primary
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 118
        tableView.register(PatientListCell.self, forCellReuseIdentifier: PatientListCell.reuseIdentifier)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureLayout() {
        view.addSubview(searchBar)
        view.addSubview(tableView)
        view.addSubview(messageLabel)

        NSLayoutConstraint.activate([
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            searchBar.heightAnchor.constraint(equalToConstant: 44),

            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 4),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            messageLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            messageLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            messageLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func configureRealtime() {
        realtimeClient.onPatientUpdated = { [weak self] in
            self?.loadPatients()
        }
    }

    private func loadPatients(showLoading: Bool = false) {
        guard !isLoading else { return }
        isLoading = true
        if showLoading {
            messageLabel.text = "Loading patients..."
            messageLabel.isHidden = false
        }

        let search = searchBar.text ?? ""
        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.fetchPatients(search: search)
                await MainActor.run {
                    self?.isLoading = false
                    self?.patients = response.patients
                    self?.tableView.reloadData()
                    self?.messageLabel.isHidden = !response.patients.isEmpty
                    self?.messageLabel.text = response.patients.isEmpty ? "No patients found." : nil
                }
            } catch {
                AppDiagnostics.error("Patient list load failed", error: error, context: [
                    "screen": "patients_index",
                    "action": "load_patients"
                ])
                await MainActor.run {
                    self?.isLoading = false
                    self?.messageLabel.text = "Unable to load patients right now."
                    self?.messageLabel.isHidden = false
                }
            }
        }
    }
}

extension PatientsViewController: UISearchBarDelegate {
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(reloadAfterSearchDelay), object: nil)
        perform(#selector(reloadAfterSearchDelay), with: nil, afterDelay: 0.35)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(reloadAfterSearchDelay), object: nil)
        loadPatients()
    }

    @objc private func reloadAfterSearchDelay() {
        loadPatients()
    }
}

extension PatientsViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        patients.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PatientListCell.reuseIdentifier, for: indexPath)
        if let cell = cell as? PatientListCell {
            cell.configure(with: patients[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        showPatient(id: patients[indexPath.row].id)
    }
}

private final class PatientListCell: UITableViewCell {
    static let reuseIdentifier = "PatientListCell"

    private let card = UIView()
    private let priorityBadge = PaddedLabel(horizontalInset: 8, verticalInset: 4)
    private let statusBadge = PaddedLabel(horizontalInset: 8, verticalInset: 4)
    private let complaintLabel = UILabel()
    private let demographicsLabel = UILabel()
    private let transportLabel = UILabel()
    private let facilityLabel = UILabel()
    private let etaLabel = UILabel()
    private let alertStack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        configureViews()
        configureLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with patient: PatientSummary) {
        priorityBadge.text = "PRI \(patient.priority)"
        priorityBadge.backgroundColor = patient.statusCode == 4 ? completedIndicatorColor : priorityColor(for: patient.priority)
        priorityBadge.textColor = patient.statusCode == 4 || patient.priority == 2 ? AppTheme.darkText : .white

        statusBadge.text = patient.status
        statusBadge.backgroundColor = patient.statusCode == 4 ? completedIndicatorColor : statusColor(for: patient.statusCode)
        statusBadge.textColor = patient.statusCode == 4 || patient.statusCode == 0 ? AppTheme.darkText : .white

        complaintLabel.text = patient.complaint
        demographicsLabel.text = "\(patient.age) / \(patient.gender) • \(patient.createdAt)"
        transportLabel.text = patient.transport
        facilityLabel.text = "\(patient.receivingFacility) • \(patient.room)"
        etaLabel.text = patient.statusCode == 4 ? nil : patient.eta

        alertStack.arrangedSubviews.forEach { view in
            alertStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        patient.alerts.forEach { alertStack.addArrangedSubview(makeAlertBadge($0)) }
    }

    private func configureViews() {
        backgroundColor = .clear
        selectionStyle = .none

        card.backgroundColor = AppTheme.cardBackground
        card.layer.cornerRadius = 8
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        [priorityBadge, statusBadge].forEach {
            $0.font = .systemFont(ofSize: 11, weight: .black)
            $0.layer.cornerRadius = 10
            $0.layer.masksToBounds = true
        }

        complaintLabel.font = .systemFont(ofSize: 16, weight: .heavy)
        complaintLabel.textColor = AppTheme.darkText
        complaintLabel.numberOfLines = 1

        demographicsLabel.font = .systemFont(ofSize: 12, weight: .medium)
        demographicsLabel.textColor = AppTheme.secondaryText

        transportLabel.font = .systemFont(ofSize: 13, weight: .bold)
        transportLabel.textColor = AppTheme.darkText
        transportLabel.numberOfLines = 1

        facilityLabel.font = .systemFont(ofSize: 12, weight: .medium)
        facilityLabel.textColor = AppTheme.secondaryText
        facilityLabel.numberOfLines = 1

        etaLabel.font = .systemFont(ofSize: 13, weight: .heavy)
        etaLabel.textColor = AppTheme.danger
        etaLabel.textAlignment = .right

        alertStack.axis = .horizontal
        alertStack.spacing = 5
    }

    private func configureLayout() {
        let badgeRow = UIStackView(arrangedSubviews: [priorityBadge, statusBadge, alertStack, UIView(), etaLabel])
        badgeRow.axis = .horizontal
        badgeRow.alignment = .center
        badgeRow.spacing = 6

        let stack = UIStackView(arrangedSubviews: [
            badgeRow,
            complaintLabel,
            demographicsLabel,
            transportLabel,
            facilityLabel
        ])
        stack.axis = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
        ])
    }

    private func makeAlertBadge(_ text: String) -> UILabel {
        let label = PaddedLabel(horizontalInset: 6, verticalInset: 3)
        label.text = text
        label.textColor = .white
        label.font = .systemFont(ofSize: 10, weight: .black)
        label.backgroundColor = AppTheme.danger
        label.layer.cornerRadius = 9
        label.layer.masksToBounds = true
        return label
    }

    private func priorityColor(for priority: Int) -> UIColor {
        switch priority {
        case 1: return AppTheme.danger
        case 2: return AppTheme.warning
        case 3: return AppTheme.success
        default: return .systemGray
        }
    }

    private func statusColor(for status: Int) -> UIColor {
        switch status {
        case 0: return AppTheme.warning
        case 1: return AppTheme.danger
        case 2, 3: return AppTheme.success
        default: return .systemGray
        }
    }

    private var completedIndicatorColor: UIColor {
        UIColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 1)
    }
}

final class PatientDetailViewController: UIViewController {
    private let patientId: Int
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let messageLabel = UILabel()
    private let modeControl = UISegmentedControl(items: ["Info", "Chat", "Map"])
    private let chatInput = UITextField()
    private let attachButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .system)
    private let composerContainer = UIView()
    private let realtimeClient = RealtimeClient.shared
    private var scrollBottomToViewConstraint: NSLayoutConstraint?
    private var scrollBottomToComposerConstraint: NSLayoutConstraint?
    private var composerBottomConstraint: NSLayoutConstraint?
    private var isLoading = false
    private var isLoadingChat = false
    private var isUploadingMedia = false
    private var isCommunicationRequestInFlight = false
    private weak var verbalReportActionButton: UIButton?
    private var verbalReportCooldownTimer: Timer?
    private var canSendChat = false
    private var currentPatient: PatientDetail?
    private var patientCreateOptions: PatientCreateOptionsResponse?
    private var chatMessages: [PatientChatMessage] = []

    init(patientId: Int) {
        self.patientId = patientId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nil
        AppTheme.applyContentBase(to: view)
        AccountMenu.install(on: self)
        configureNavigationAppearance()
        configureViews()
        configureLayout()
        configureRealtime()
        configureKeyboardObservers()
        loadPatient(showLoading: true)
    }

    deinit {
        stopVerbalReportCooldownTimer()
        NotificationCenter.default.removeObserver(self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        configureRealtime()
        realtimeClient.connect()
        updateVerbalReportActionButton()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopVerbalReportCooldownTimer()
        realtimeClient.disconnect()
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
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        modeControl.selectedSegmentIndex = 0
        modeControl.selectedSegmentTintColor = AppTheme.primary
        modeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        modeControl.setTitleTextAttributes([.foregroundColor: AppTheme.darkText], for: .normal)
        modeControl.addTarget(self, action: #selector(modeChanged), for: .valueChanged)

        chatInput.placeholder = "Message patient team"
        chatInput.borderStyle = .none
        chatInput.font = .systemFont(ofSize: 15, weight: .regular)
        chatInput.returnKeyType = .send
        chatInput.delegate = self

        attachButton.setImage(UIImage(systemName: "paperclip"), for: .normal)
        attachButton.tintColor = AppTheme.primary
        attachButton.backgroundColor = UIColor.black.withAlphaComponent(0.04)
        attachButton.layer.cornerRadius = 17
        attachButton.accessibilityLabel = "Attach image"
        attachButton.addTarget(self, action: #selector(attachMediaTapped), for: .touchUpInside)

        sendButton.setTitle("Send", for: .normal)
        sendButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
        sendButton.setTitleColor(AppTheme.primary, for: .normal)
        sendButton.addTarget(self, action: #selector(sendChatTapped), for: .touchUpInside)

        composerContainer.backgroundColor = AppTheme.cardBackground
        composerContainer.layer.cornerRadius = 8
        composerContainer.layer.borderWidth = 1
        composerContainer.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        composerContainer.translatesAutoresizingMaskIntoConstraints = false
        composerContainer.isHidden = true

        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
    }

    @objc private func modeChanged() {
        renderSelectedMode()
        if modeControl.selectedSegmentIndex == 1 {
            loadChat(showLoading: chatMessages.isEmpty)
        }
    }

    private func configureLayout() {
        modeControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        view.addSubview(modeControl)
        view.addSubview(composerContainer)
        scrollView.addSubview(contentStack)
        configureComposerLayout()

        scrollBottomToViewConstraint = scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        scrollBottomToComposerConstraint = scrollView.bottomAnchor.constraint(equalTo: composerContainer.topAnchor, constant: -10)
        scrollBottomToViewConstraint?.isActive = true

        NSLayoutConstraint.activate([
            modeControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            modeControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            modeControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            modeControl.heightAnchor.constraint(equalToConstant: 32),

            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: modeControl.bottomAnchor, constant: 10),

            composerContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            composerContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            composerContainer.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),

            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -24)
        ])

        composerBottomConstraint = composerContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        composerBottomConstraint?.isActive = true
    }

    private func configureComposerLayout() {
        let stack = UIStackView(arrangedSubviews: [attachButton, chatInput, sendButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        composerContainer.addSubview(stack)

        NSLayoutConstraint.activate([
            attachButton.widthAnchor.constraint(equalToConstant: 34),
            attachButton.heightAnchor.constraint(equalToConstant: 34),
            stack.leadingAnchor.constraint(equalTo: composerContainer.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: composerContainer.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: composerContainer.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: composerContainer.bottomAnchor, constant: -10)
        ])
    }

    private func configureRealtime() {
        realtimeClient.onPatientUpdated = { [weak self] in
            self?.loadPatient()
            if self?.modeControl.selectedSegmentIndex == 1 {
                self?.loadChat()
            }
        }
    }

    private func configureKeyboardObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillChangeFrame),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillChangeFrame),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    @objc private func keyboardWillChangeFrame(_ notification: Notification) {
        guard
            let userInfo = notification.userInfo,
            let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval,
            let keyboardFrame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }

        let convertedFrame = view.convert(keyboardFrame, from: nil)
        let overlap = max(0, view.bounds.maxY - convertedFrame.minY - view.safeAreaInsets.bottom)
        composerBottomConstraint?.constant = -8 - overlap

        UIView.animate(withDuration: duration) {
            self.view.layoutIfNeeded()
        }
    }

    private func loadPatient(showLoading: Bool = false) {
        guard !isLoading else { return }
        isLoading = true
        if showLoading {
            showMessage("Loading patient report...")
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await StatCommAPI.shared.fetchPatient(id: self.patientId)
                await MainActor.run {
                    self.isLoading = false
                    self.render(response.patient)
                }
            } catch {
                AppDiagnostics.error("Patient detail load failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "load_patient",
                    "patient_id": "\(self.patientId)"
                ])
                await MainActor.run {
                    self.isLoading = false
                    self.showMessage("Unable to load this patient right now.")
                }
            }
        }
    }

    private func render(_ patient: PatientDetail) {
        currentPatient = patient
        title = nil
        renderSelectedMode()
    }

    private func renderSelectedMode() {
        clearContent()

        guard let patient = currentPatient else {
            showMessage("Unable to load this patient right now.", includeModeControl: false)
            return
        }

        if modeControl.selectedSegmentIndex == 1 {
            setComposerVisible(true)
            renderChat()
            return
        }

        if modeControl.selectedSegmentIndex == 2 {
            setComposerVisible(false)
            renderMap(patient)
            return
        }

        setComposerVisible(false)
        renderInfo(patient)
    }

    private func renderInfo(_ patient: PatientDetail) {
        let canEditClinical = canEditClinicalFields(patient)
        let canEditRoom = canEditRoomField(patient)
        contentStack.addArrangedSubview(makeHeader(patient))
        if shouldShowOngoingConsultBanner(for: patient) {
            contentStack.addArrangedSubview(makeOngoingConsultBanner())
        }
        if canRequestCommunication(for: patient) {
            contentStack.addArrangedSubview(makeCommunicationActions(for: patient))
        } else if patient.statusCode < 4, patient.canCompleteConsult {
            contentStack.addArrangedSubview(makeConsultCompletionAction(for: patient))
        }
        var transportRows = [
            EditRow("Unit", patient.transport, nil),
            EditRow("Hospital", patient.receivingFacility, canEditClinical ? { [weak self] in self?.editHospital() } : nil),
            EditRow("Room", patient.room, canEditRoom ? { [weak self] in self?.editRoom() } : nil),
            EditRow("Method", patient.transportType, nil),
            EditRow("Age", patient.age, canEditClinical ? { [weak self] in self?.editAge() } : nil),
            EditRow("Alert", alertSummary(for: patient), canEditClinical ? { [weak self] in self?.editAlerts() } : nil),
            EditRow("Status", patient.status, canEditClinical ? { [weak self] in self?.editStatus() } : nil)
        ]
        if patient.statusCode < 4 {
            transportRows.insert(EditRow("ETA", patient.eta, nil), at: 4)
        }
        contentStack.addArrangedSubview(makeInfoSection(title: "Transport", rows: transportRows, showsRowBorders: false))
        contentStack.addArrangedSubview(makeVitalsSection(patient.vitals))
        contentStack.addArrangedSubview(makeNarrativeSection(patient.narrative, editable: canEditClinical))
        contentStack.addArrangedSubview(makeChipSection(title: "Symptoms", values: patient.associatedSymptoms, action: canEditClinical ? { [weak self] in self?.editList(field: "associatedSymptoms", title: "Symptoms", current: patient.associatedSymptoms) } : nil))
        contentStack.addArrangedSubview(makeChipSection(title: "Interventions", values: patient.interventions, action: canEditClinical ? { [weak self] in self?.editList(field: "interventions", title: "Interventions", current: patient.interventions) } : nil))
        contentStack.addArrangedSubview(makeChipSection(title: "Care Team", values: patient.careTeam))
    }

    private func canEditClinicalFields(_ patient: PatientDetail) -> Bool {
        guard patient.canEdit else { return false }
        if patient.canEditClinical { return true }

        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return [
            "paramedic",
            "paramedic administrator",
            "nurse",
            "nurse administrator",
            "nursing administrator",
        ].contains(role)
    }

    private func canEditRoomField(_ patient: PatientDetail) -> Bool {
        guard patient.canEdit else { return false }
        if patient.canEditRoom { return true }

        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return [
            "nurse",
            "nurse administrator",
            "nursing administrator",
        ].contains(role)
    }

    private func canRequestCommunication(for patient: PatientDetail) -> Bool {
        guard patient.statusCode < 4, patient.receiveTeamId != nil else { return false }
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return role == "paramedic" || role == "paramedic administrator"
    }

    private func shouldShowOngoingConsultBanner(for patient: PatientDetail) -> Bool {
        guard patient.statusCode < 4, patient.hasActiveConsult else { return false }

        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return [
            "nurse",
            "nurse administrator",
            "nursing administrator",
        ].contains(role)
    }

    private func clearContent() {
        contentStack.arrangedSubviews.forEach { view in
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func showMessage(_ message: String) {
        showMessage(message, includeModeControl: true)
    }

    private func showMessage(_ message: String, includeModeControl: Bool) {
        clearContent()
        setComposerVisible(false)
        messageLabel.text = message
        contentStack.addArrangedSubview(messageLabel)
    }

    private func loadChat(showLoading: Bool = false) {
        guard !isLoadingChat else { return }
        isLoadingChat = true
        if showLoading {
            chatMessages = []
            renderSelectedMode()
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await StatCommAPI.shared.fetchPatientChat(patientId: self.patientId)
                await MainActor.run {
                    self.isLoadingChat = false
                    self.canSendChat = response.canSend
                    self.chatMessages = response.messages
                    if self.modeControl.selectedSegmentIndex == 1 {
                        self.renderSelectedMode()
                    }
                }
            } catch {
                AppDiagnostics.error("Patient chat load failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "load_chat",
                    "patient_id": "\(self.patientId)"
                ])
                await MainActor.run {
                    self.isLoadingChat = false
                    if self.modeControl.selectedSegmentIndex == 1 {
                        self.renderChatError()
                    }
                }
            }
        }
    }

    @objc private func sendChatTapped() {
        guard !isUploadingMedia else { return }
        let body = (chatInput.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }

        chatInput.text = nil
        sendButton.isEnabled = false

        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await StatCommAPI.shared.sendPatientChat(patientId: self.patientId, message: body)
                await MainActor.run {
                    self.sendButton.isEnabled = true
                    self.canSendChat = response.canSend
                    self.chatMessages = response.messages
                    self.renderSelectedMode()
                }
            } catch {
                AppDiagnostics.error("Patient chat send failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "send_chat",
                    "patient_id": "\(self.patientId)"
                ])
                await MainActor.run {
                    self.sendButton.isEnabled = true
                    self.chatInput.text = body
                }
            }
        }
    }

    @objc private func attachMediaTapped() {
        guard canSendChat, canUploadPatientMedia, !isUploadingMedia else { return }

        view.endEditing(true)
        let sheet = UIAlertController(title: "Add Image", message: nil, preferredStyle: .actionSheet)

        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            sheet.addAction(UIAlertAction(title: "Take Photo", style: .default) { [weak self] _ in
                self?.presentCameraPicker()
            })
        }

        sheet.addAction(UIAlertAction(title: "Photo Library", style: .default) { [weak self] _ in
            self?.presentPhotoLibraryPicker()
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = attachButton
            popover.sourceRect = attachButton.bounds
        }

        present(sheet, animated: true)
    }

    private func presentPhotoLibraryPicker() {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    private func presentCameraPicker() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            showUploadError("Camera is not available on this device.")
            return
        }

        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image"]
        picker.cameraCaptureMode = .photo
        picker.delegate = self
        present(picker, animated: true)
    }

    private func uploadMediaImage(_ image: UIImage) {
        guard let imageData = resizedJPEGData(from: image) else {
            AppDiagnostics.warning("Patient media preparation failed", context: [
                "screen": "patient_detail",
                "action": "prepare_media",
                "patient_id": "\(patientId)"
            ])
            showUploadError("That image could not be prepared for upload.")
            return
        }

        isUploadingMedia = true
        configureChatComposer()

        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await StatCommAPI.shared.uploadPatientMedia(patientId: self.patientId, imageData: imageData)
                await MainActor.run {
                    self.isUploadingMedia = false
                    self.canSendChat = response.canSend
                    self.chatMessages = response.messages
                    self.renderSelectedMode()
                }
            } catch {
                AppDiagnostics.error("Patient media upload failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "upload_media",
                    "patient_id": "\(self.patientId)"
                ])
                await MainActor.run {
                    self.isUploadingMedia = false
                    self.configureChatComposer()
                    self.showUploadError("Unable to upload that image right now.")
                }
            }
        }
    }

    private func resizedJPEGData(from image: UIImage) -> Data? {
        let maxDimension: CGFloat = 1600
        let longestSide = max(image.size.width, image.size.height)
        let targetSize: CGSize

        if longestSide > maxDimension {
            let scale = maxDimension / longestSide
            targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        } else {
            targetSize = image.size
        }

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let renderedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        return renderedImage.jpegData(compressionQuality: 0.82)
    }

    private func showUploadError(_ message: String) {
        let alert = UIAlertController(title: "Image Upload", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func renderChat() {
        let stack = sectionStack(title: "Team Chat")

        if isLoadingChat && chatMessages.isEmpty {
            let loading = UILabel()
            loading.text = "Loading chat..."
            loading.textColor = AppTheme.secondaryText
            loading.font = .systemFont(ofSize: 14, weight: .semibold)
            loading.textAlignment = .center
            stack.addArrangedSubview(loading)
        } else if chatMessages.isEmpty {
            let empty = UILabel()
            empty.text = "No chat messages yet."
            empty.textColor = AppTheme.secondaryText
            empty.font = .systemFont(ofSize: 14, weight: .semibold)
            empty.textAlignment = .center
            stack.addArrangedSubview(empty)
        } else {
            chatMessages.forEach { stack.addArrangedSubview(makeMessageRow($0)) }
        }

        contentStack.addArrangedSubview(wrapCard(stack))
        configureChatComposer()
        scrollChatToBottom()
    }

    private func renderChatError() {
        clearContent()
        setComposerVisible(true)
        let stack = sectionStack(title: "Team Chat")
        let label = UILabel()
        label.text = "Unable to load chat right now."
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textAlignment = .center
        stack.addArrangedSubview(label)
        contentStack.addArrangedSubview(wrapCard(stack))
    }

    private func renderMap(_ patient: PatientDetail) {
        let stack = sectionStack(title: "Ambulance Location")

        guard let location = patient.ambulanceLocation else {
            let empty = UILabel()
            empty.text = "No ambulance location has been received yet."
            empty.textColor = AppTheme.secondaryText
            empty.font = .systemFont(ofSize: 14, weight: .semibold)
            empty.textAlignment = .center
            empty.numberOfLines = 0
            stack.addArrangedSubview(empty)
            contentStack.addArrangedSubview(wrapCard(stack))
            return
        }

        let coordinate = CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
        let mapView = MKMapView()
        mapView.translatesAutoresizingMaskIntoConstraints = false
        mapView.layer.cornerRadius = 8
        mapView.layer.masksToBounds = true
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.heightAnchor.constraint(equalToConstant: 360).isActive = true

        let annotation = MKPointAnnotation()
        annotation.coordinate = coordinate
        annotation.title = location.label
        annotation.subtitle = location.detail
        mapView.addAnnotation(annotation)
        mapView.setRegion(
            MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: 3500,
                longitudinalMeters: 3500
            ),
            animated: false
        )

        let detailLabel = UILabel()
        detailLabel.text = mapDetailText(for: location)
        detailLabel.textColor = AppTheme.secondaryText
        detailLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        detailLabel.numberOfLines = 0

        stack.addArrangedSubview(mapView)
        stack.addArrangedSubview(detailLabel)
        contentStack.addArrangedSubview(wrapCard(stack))
    }

    private func mapDetailText(for location: PatientAmbulanceLocation) -> String {
        let detail = location.detail?.trimmingCharacters(in: .whitespacesAndNewlines)
        let updated = location.updatedAt?.trimmingCharacters(in: .whitespacesAndNewlines)
        let secondary = [detail, updated.map { "Updated \($0)" }]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " • ")

        return secondary.isEmpty ? location.label : "\(location.label) • \(secondary)"
    }

    private func makeMessageRow(_ message: PatientChatMessage) -> UIView {
        if message.system {
            let label = UILabel()
            label.text = message.body
            label.textColor = AppTheme.secondaryText
            label.font = .systemFont(ofSize: 12, weight: .bold)
            label.textAlignment = .center
            label.numberOfLines = 0
            return label
        }

        let nameLabel = UILabel()
        nameLabel.text = message.mine ? "You" : message.fromName
        nameLabel.textColor = message.mine ? .white.withAlphaComponent(0.88) : AppTheme.secondaryText
        nameLabel.font = .systemFont(ofSize: 11, weight: .heavy)

        let bodyLabel = UILabel()
        bodyLabel.text = message.body
        bodyLabel.textColor = message.mine ? .white : AppTheme.darkText
        bodyLabel.font = .systemFont(ofSize: 14, weight: .regular)
        bodyLabel.numberOfLines = 0

        let imageView = AuthenticatedImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 10
        imageView.backgroundColor = UIColor.black.withAlphaComponent(0.06)

        let metaLabel = UILabel()
        let team = message.fromTeam.map { " • \($0)" } ?? ""
        metaLabel.text = "\(message.createdAt)\(team)"
        metaLabel.textColor = message.mine ? .white.withAlphaComponent(0.72) : AppTheme.secondaryText
        metaLabel.font = .systemFont(ofSize: 10, weight: .semibold)
        metaLabel.numberOfLines = 1

        let arrangedSubviews: [UIView]
        if message.type == "image", let mediaUrl = message.mediaUrl {
            imageView.load(urlString: mediaUrl)
            imageView.isUserInteractionEnabled = true
            imageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(chatImageTapped(_:))))
            imageView.accessibilityLabel = mediaUrl
            arrangedSubviews = [nameLabel, imageView, metaLabel]
        } else {
            arrangedSubviews = [nameLabel, bodyLabel, metaLabel]
        }

        let bubbleStack = UIStackView(arrangedSubviews: arrangedSubviews)
        bubbleStack.axis = .vertical
        bubbleStack.spacing = 4
        bubbleStack.translatesAutoresizingMaskIntoConstraints = false

        let bubble = UIView()
        bubble.backgroundColor = message.mine ? AppTheme.primary : UIColor(red: 0.95, green: 0.97, blue: 0.99, alpha: 1)
        bubble.layer.cornerRadius = 14
        bubble.addSubview(bubbleStack)

        NSLayoutConstraint.activate([
            bubbleStack.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 12),
            bubbleStack.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -12),
            bubbleStack.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 9),
            bubbleStack.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -9),
            bubble.widthAnchor.constraint(lessThanOrEqualToConstant: 285)
        ])

        if message.type == "image", message.mediaUrl != nil {
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 230),
                imageView.heightAnchor.constraint(equalToConstant: 172)
            ])
        }

        let spacer = UIView()
        let row = UIStackView(arrangedSubviews: message.mine ? [spacer, bubble] : [bubble, spacer])
        row.axis = .horizontal
        row.alignment = .top
        return row
    }

    @objc private func chatImageTapped(_ recognizer: UITapGestureRecognizer) {
        guard
            let imageView = recognizer.view as? AuthenticatedImageView,
            let mediaUrl = imageView.accessibilityLabel
        else { return }

        let preview = ImagePreviewViewController(urlString: mediaUrl)
        let navigationController = UINavigationController(rootViewController: preview)
        navigationController.modalPresentationStyle = .fullScreen
        present(navigationController, animated: true)
    }

    private func configureChatComposer() {
        let canAttach = canSendChat && canUploadPatientMedia && !isUploadingMedia
        composerContainer.backgroundColor = canSendChat ? AppTheme.cardBackground : UIColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1)
        attachButton.isHidden = !canUploadPatientMedia
        attachButton.isEnabled = canAttach
        attachButton.alpha = canAttach ? 1 : 0.45
        chatInput.isEnabled = canSendChat && !isUploadingMedia
        sendButton.isEnabled = canSendChat && !isUploadingMedia
        chatInput.placeholder = canSendChat
            ? (isUploadingMedia ? "Uploading image..." : "Message patient team")
            : "Completed case. Chat is closed."
    }

    private var canUploadPatientMedia: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return [
            "paramedic",
            "paramedic administrator",
            "nurse",
            "nurse administrator",
            "nursing administrator",
        ].contains(role)
    }

    private func setComposerVisible(_ visible: Bool) {
        composerContainer.isHidden = !visible
        scrollBottomToViewConstraint?.isActive = !visible
        scrollBottomToComposerConstraint?.isActive = visible
    }

    private func scrollChatToBottom() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.view.layoutIfNeeded()
            let bottomOffset = max(0, self.scrollView.contentSize.height - self.scrollView.bounds.height)
            self.scrollView.setContentOffset(CGPoint(x: 0, y: bottomOffset), animated: true)
        }
    }

    private func makeHeader(_ patient: PatientDetail) -> UIView {
        let complaintLabel = UILabel()
        complaintLabel.text = patient.complaint
        complaintLabel.textColor = AppTheme.darkText
        complaintLabel.font = .systemFont(ofSize: 20, weight: .black)
        complaintLabel.numberOfLines = 2

        let metaLabel = UILabel()
        metaLabel.text = "\(patient.age) / \(patient.gender) • \(patient.createdAt)"
        metaLabel.textColor = AppTheme.secondaryText
        metaLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        metaLabel.numberOfLines = 1

        let priorityBadge = makeBadge("PRI \(patient.priority)", color: priorityColor(for: patient.priority), textColor: patient.priority == 2 ? AppTheme.darkText : .white)
        let statusBadge = makeBadge(patient.status, color: statusColor(for: patient.statusCode), textColor: patient.statusCode == 0 ? AppTheme.darkText : .white)
        if canEditClinicalFields(patient) {
            priorityBadge.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(editPriority)))
            priorityBadge.isUserInteractionEnabled = true
            statusBadge.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(editStatus)))
            statusBadge.isUserInteractionEnabled = true
            complaintLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(editComplaint)))
            complaintLabel.isUserInteractionEnabled = true
        }

        let badgeRow = UIStackView(arrangedSubviews: [priorityBadge, statusBadge])
        badgeRow.axis = .horizontal
        badgeRow.spacing = 6
        patient.alerts.forEach { badgeRow.addArrangedSubview(makeBadge($0, color: AppTheme.danger, textColor: .white)) }

        let leftStack = UIStackView(arrangedSubviews: [badgeRow, complaintLabel, metaLabel])
        leftStack.axis = .vertical
        leftStack.spacing = 7
        leftStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        if patient.statusCode >= 4 {
            let row = UIStackView(arrangedSubviews: [leftStack])
            row.axis = .horizontal
            row.alignment = .fill
            return wrapCard(row)
        }

        let etaTitleLabel = UILabel()
        etaTitleLabel.text = "ETA"
        etaTitleLabel.textColor = AppTheme.secondaryText
        etaTitleLabel.font = .systemFont(ofSize: 9, weight: .black)
        etaTitleLabel.textAlignment = .center

        let etaValueLabel = UILabel()
        etaValueLabel.text = patient.eta
        etaValueLabel.textColor = AppTheme.darkText
        etaValueLabel.font = .systemFont(ofSize: 13, weight: .black)
        etaValueLabel.textAlignment = .center
        etaValueLabel.numberOfLines = 2
        etaValueLabel.adjustsFontSizeToFitWidth = true
        etaValueLabel.minimumScaleFactor = 0.72

        let etaStack = UIStackView(arrangedSubviews: [etaTitleLabel, etaValueLabel])
        etaStack.axis = .vertical
        etaStack.alignment = .fill
        etaStack.spacing = 2
        etaStack.translatesAutoresizingMaskIntoConstraints = false

        let etaBox = UIView()
        etaBox.backgroundColor = UIColor(red: 0.973, green: 0.980, blue: 0.988, alpha: 1)
        etaBox.layer.cornerRadius = 7
        etaBox.layer.borderWidth = 1
        etaBox.layer.borderColor = UIColor.black.withAlphaComponent(0.07).cgColor
        etaBox.addSubview(etaStack)
        etaBox.setContentCompressionResistancePriority(.required, for: .horizontal)
        etaBox.setContentHuggingPriority(.required, for: .horizontal)

        NSLayoutConstraint.activate([
            etaBox.widthAnchor.constraint(equalToConstant: 72),
            etaBox.heightAnchor.constraint(greaterThanOrEqualToConstant: 46),
            etaStack.leadingAnchor.constraint(equalTo: etaBox.leadingAnchor, constant: 7),
            etaStack.trailingAnchor.constraint(equalTo: etaBox.trailingAnchor, constant: -7),
            etaStack.topAnchor.constraint(greaterThanOrEqualTo: etaBox.topAnchor, constant: 8),
            etaStack.bottomAnchor.constraint(lessThanOrEqualTo: etaBox.bottomAnchor, constant: -8),
            etaStack.centerYAnchor.constraint(equalTo: etaBox.centerYAnchor)
        ])

        let row = UIStackView(arrangedSubviews: [leftStack, etaBox])
        row.axis = .horizontal
        row.alignment = .fill
        row.spacing = 10
        return wrapCard(row)
    }

    private func makeOngoingConsultBanner() -> UIView {
        let iconLabel = UILabel()
        iconLabel.text = "!"
        iconLabel.textColor = .white
        iconLabel.font = .systemFont(ofSize: 15, weight: .black)
        iconLabel.textAlignment = .center
        iconLabel.backgroundColor = AppTheme.primary
        iconLabel.layer.cornerRadius = 11
        iconLabel.layer.masksToBounds = true
        iconLabel.widthAnchor.constraint(equalToConstant: 22).isActive = true
        iconLabel.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let titleLabel = UILabel()
        titleLabel.text = "Ongoing Consult"
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 14, weight: .black)
        titleLabel.numberOfLines = 1

        let subtitleLabel = UILabel()
        subtitleLabel.text = "Physician consult is active"
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        subtitleLabel.numberOfLines = 1

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.spacing = 1

        let row = UIStackView(arrangedSubviews: [iconLabel, textStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 10
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)

        let banner = UIView()
        banner.backgroundColor = UIColor(red: 0.90, green: 0.97, blue: 0.96, alpha: 1)
        banner.layer.cornerRadius = 8
        banner.layer.borderWidth = 1
        banner.layer.borderColor = AppTheme.primary.withAlphaComponent(0.34).cgColor
        banner.translatesAutoresizingMaskIntoConstraints = false
        banner.addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: banner.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: banner.trailingAnchor),
            row.topAnchor.constraint(equalTo: banner.topAnchor),
            row.bottomAnchor.constraint(equalTo: banner.bottomAnchor)
        ])

        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.48
        pulse.duration = 1.15
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        banner.layer.add(pulse, forKey: "ongoingConsultPulse")

        return banner
    }

    private func makeCommunicationActions(for patient: PatientDetail) -> UIView {
        let consultButton = makeCommunicationButton(title: "Physician Consult", backgroundColor: AppTheme.primary)
        consultButton.addTarget(self, action: #selector(requestConsultTapped), for: .touchUpInside)
        if patient.hasActiveConsult {
            consultButton.setTitle(patient.canCancelConsult ? "Cancel Consult" : "Consult Active", for: .normal)
            consultButton.backgroundColor = patient.canCancelConsult ? AppTheme.danger : AppTheme.mutedText
            consultButton.isEnabled = patient.canCancelConsult && patient.activeConsultRequestId != nil
            consultButton.alpha = consultButton.isEnabled ? 1 : 0.62
        }

        let verbalButton = makeCommunicationButton(title: "Verbal Report", backgroundColor: AppTheme.danger)
        verbalButton.addTarget(self, action: #selector(requestVerbalReportTapped), for: .touchUpInside)
        verbalReportActionButton = verbalButton
        updateVerbalReportActionButton()

        let row = UIStackView(arrangedSubviews: [consultButton, verbalButton])
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4),
            consultButton.heightAnchor.constraint(equalToConstant: 34),
            verbalButton.heightAnchor.constraint(equalToConstant: 34)
        ])
        return container
    }

    private func makeConsultCompletionAction(for patient: PatientDetail) -> UIView {
        let button = makeCommunicationButton(title: "Consult Complete", backgroundColor: AppTheme.success)
        button.addTarget(self, action: #selector(completeConsultTapped), for: .touchUpInside)

        let container = UIView()
        button.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            button.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            button.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            button.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4),
            button.heightAnchor.constraint(equalToConstant: 34)
        ])
        return container
    }

    private func makeCommunicationButton(title: String, backgroundColor: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        button.configuration = nil
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 12, weight: .heavy)
        button.backgroundColor = backgroundColor
        button.layer.cornerRadius = 8
        button.layer.masksToBounds = true
        return button
    }

    @objc private func requestConsultTapped() {
        if currentPatient?.canCancelConsult == true {
            confirmCancelConsult()
            return
        }

        sendCommunicationRequest(kind: .consult)
    }

    @objc private func requestVerbalReportTapped() {
        guard !VerbalReportCooldown.isActive else {
            updateVerbalReportActionButton()
            return
        }

        sendCommunicationRequest(kind: .verbalReport)
    }

    private func updateVerbalReportActionButton() {
        guard let button = verbalReportActionButton else { return }

        let cooldownRemaining = VerbalReportCooldown.remainingSeconds
        let isCoolingDown = cooldownRemaining > 0
        button.isEnabled = !isCommunicationRequestInFlight && !isCoolingDown
        button.alpha = button.isEnabled ? 1 : 0.62
        button.setTitle(isCoolingDown ? "Wait \(cooldownRemaining)s" : "Verbal Report", for: .normal)
        button.backgroundColor = isCoolingDown ? AppTheme.mutedText : AppTheme.danger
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

            self.updateVerbalReportActionButton()
        }
    }

    private func stopVerbalReportCooldownTimer() {
        verbalReportCooldownTimer?.invalidate()
        verbalReportCooldownTimer = nil
    }

    @objc private func completeConsultTapped() {
        guard !isCommunicationRequestInFlight,
              let requestId = currentPatient?.activeConsultRequestId
        else { return }

        isCommunicationRequestInFlight = true
        updateVerbalReportActionButton()
        Task { [weak self] in
            guard let self else { return }

            do {
                _ = try await StatCommAPI.shared.completeCommunicationRequest(id: requestId)
                await RadioService.shared.disconnect()
                await MainActor.run {
                    self.isCommunicationRequestInFlight = false
                    self.returnToDashboard()
                }
            } catch {
                AppDiagnostics.error("Consult completion failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "consult_complete",
                    "patient_id": "\(self.patientId)",
                    "communication_request_id": "\(requestId)"
                ])
                await MainActor.run {
                    self.isCommunicationRequestInFlight = false
                    self.showConsultCompletionError()
                }
            }
        }
    }

    private func confirmCancelConsult() {
        guard let requestId = currentPatient?.activeConsultRequestId else { return }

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
        Task { [weak self] in
            guard let self else { return }

            do {
                _ = try await StatCommAPI.shared.cancelCommunicationRequest(id: requestId)
                await RadioService.shared.disconnect()
                await MainActor.run {
                    self.isCommunicationRequestInFlight = false
                    self.loadPatient()
                    self.showConsultCancelled()
                }
            } catch {
                AppDiagnostics.error("Consult cancellation failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "consult_cancel",
                    "patient_id": "\(self.patientId)",
                    "communication_request_id": "\(requestId)"
                ])
                await MainActor.run {
                    self.isCommunicationRequestInFlight = false
                    self.showConsultCancellationError()
                }
            }
        }
    }

    private func returnToDashboard() {
        if let tabBarController {
            tabBarController.selectedIndex = 0
            if let dashboardNavigation = tabBarController.viewControllers?.first as? UINavigationController {
                dashboardNavigation.popToRootViewController(animated: false)
            }
        }

        navigationController?.popToRootViewController(animated: false)
    }

    private enum CommunicationKind {
        case consult
        case verbalReport
    }

    private func sendCommunicationRequest(kind: CommunicationKind) {
        guard !isCommunicationRequestInFlight,
              let patient = currentPatient,
              let receiveTeamId = patient.receiveTeamId
        else { return }

        if kind == .verbalReport {
            VerbalReportCooldown.start()
        }
        isCommunicationRequestInFlight = true
        updateVerbalReportActionButton()

        Task { [weak self] in
            guard let self else { return }

            do {
                let response: CommunicationRequestResponse
                switch kind {
                case .consult:
                    response = try await StatCommAPI.shared.requestConsult(receiveTeamId: receiveTeamId, patientId: self.patientId)
                case .verbalReport:
                    response = try await StatCommAPI.shared.requestVerbalReport(receiveTeamId: receiveTeamId, patientId: self.patientId)
                }

                if let channel = response.channel {
                    await RadioService.shared.connect(to: channel)
                } else {
                    AppDiagnostics.warning("Communication request returned no radio channel", context: [
                        "screen": "patient_detail",
                        "action": kind == .consult ? "consult_request" : "verbal_report_request",
                        "patient_id": "\(self.patientId)",
                        "hospital_id": "\(receiveTeamId)"
                    ])
                }

                await MainActor.run {
                    self.isCommunicationRequestInFlight = false
                    self.updateVerbalReportActionButton()
                    self.showCommunicationRequestSent(kind: kind)
                    if kind == .consult {
                        self.loadPatient()
                    }
                }
            } catch {
                if case StatCommAPIError.httpError(429, _) = error, kind == .verbalReport {
                    AppDiagnostics.warning("Verbal report request cooldown active", context: [
                        "screen": "patient_detail",
                        "action": "verbal_report_request",
                        "patient_id": "\(self.patientId)",
                        "hospital_id": "\(receiveTeamId)"
                    ])
                } else {
                    AppDiagnostics.error("Communication request failed", error: error, context: [
                        "screen": "patient_detail",
                        "action": kind == .consult ? "consult_request" : "verbal_report_request",
                        "patient_id": "\(self.patientId)",
                        "hospital_id": "\(receiveTeamId)"
                    ])
                }
                await MainActor.run {
                    self.isCommunicationRequestInFlight = false
                    self.updateVerbalReportActionButton()
                    self.showCommunicationRequestError()
                }
            }
        }
    }

    private func showCommunicationRequestSent(kind: CommunicationKind) {
        let title = kind == .consult ? "Consult Requested" : "Verbal Report Requested"
        let message = kind == .consult
            ? "The receiving team has been notified and your radio is connecting to the consult channel."
            : "The receiving team has been notified and your radio is connecting to the primary channel."
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showCommunicationRequestError() {
        let alert = UIAlertController(title: "Request Failed", message: "Please try again in a moment.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showConsultCompletionError() {
        let alert = UIAlertController(title: "Unable to Complete Consult", message: "Please try again in a moment.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showConsultCancelled() {
        let alert = UIAlertController(title: "Consult Cancelled", message: "The hospital team has been notified.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showConsultCancellationError() {
        let alert = UIAlertController(title: "Unable to Cancel Consult", message: "Please try again in a moment.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func alertSummary(for patient: PatientDetail) -> String {
        patient.alerts.isEmpty ? "None" : patient.alerts.joined(separator: ", ")
    }

    private func makeInfoSection(title: String, rows: [EditRow], showsRowBorders: Bool = true) -> UIView {
        let stack = sectionStack(title: title)
        rows.forEach { row in
            stack.addArrangedSubview(makeInfoRow(
                label: row.label,
                value: row.value,
                action: row.action,
                showsBorder: showsRowBorders
            ))
        }
        return wrapCard(stack)
    }

    private func makeVitalsSection(_ vitals: [DashboardVital]) -> UIView {
        let stack = sectionStack(title: "Latest Vitals")
        if currentPatient.map(canEditClinicalFields) == true {
            let addButton = UIButton(type: .system)
            addButton.setTitle("Add Vitals", for: .normal)
            addButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
            addButton.contentHorizontalAlignment = .left
            addButton.addTarget(self, action: #selector(addVitalsTapped), for: .touchUpInside)
            stack.addArrangedSubview(addButton)
        }
        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 6
        stride(from: 0, to: vitals.count, by: 2).forEach { index in
            let row = UIStackView(arrangedSubviews: [
                makeVitalTile(vitals[index]),
                index + 1 < vitals.count ? makeVitalTile(vitals[index + 1]) : UIView()
            ])
            row.axis = .horizontal
            row.spacing = 6
            row.distribution = .fillEqually
            grid.addArrangedSubview(row)
        }
        stack.addArrangedSubview(grid)
        return wrapCard(stack)
    }

    private func makeNarrativeSection(_ narrative: String, editable: Bool) -> UIView {
        let stack = sectionStack(title: "Narrative")
        let label = UILabel()
        label.text = narrative
        label.textColor = UIColor(red: 0.20, green: 0.25, blue: 0.32, alpha: 1)
        label.font = .systemFont(ofSize: 14, weight: .regular)
        label.numberOfLines = 0
        stack.addArrangedSubview(label)
        let card = wrapCard(stack)
        if editable {
            card.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(editNarrative)))
            card.isUserInteractionEnabled = true
        }
        return card
    }

    private func makeChipSection(title: String, values: [String], action: (() -> Void)? = nil) -> UIView {
        let stack = sectionStack(title: title)
        let label = UILabel()
        label.text = values.isEmpty ? "None recorded." : values.joined(separator: " • ")
        label.textColor = values.isEmpty ? AppTheme.secondaryText : AppTheme.darkText
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.numberOfLines = 0
        stack.addArrangedSubview(label)
        let card = ActionCard(content: stack)
        card.action = action
        return card
    }

    private func sectionStack(title: String) -> UIStackView {
        let label = UILabel()
        label.text = title
        label.textColor = AppTheme.darkText
        label.font = .systemFont(ofSize: 14, weight: .heavy)
        let stack = UIStackView(arrangedSubviews: [label])
        stack.axis = .vertical
        stack.spacing = 8
        return stack
    }

    private func makeInfoRow(label: String, value: String, action: (() -> Void)?, showsBorder: Bool = true) -> UIView {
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
        row.alignment = .top
        row.spacing = 10
        labelView.widthAnchor.constraint(equalToConstant: 86).isActive = true
        let container = ActionCard(content: row, inset: 0, showsBorder: showsBorder)
        container.action = action
        return container
    }

    private func makeVitalTile(_ vital: DashboardVital) -> UIView {
        let label = UILabel()
        label.text = vital.label
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 10, weight: .heavy)

        let value = UILabel()
        value.text = vital.value
        value.textColor = AppTheme.darkText
        value.font = .systemFont(ofSize: 14, weight: .heavy)

        let stack = UIStackView(arrangedSubviews: [label, value])
        stack.axis = .vertical
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false

        let tile = UIView()
        tile.backgroundColor = UIColor(red: 0.973, green: 0.980, blue: 0.988, alpha: 1)
        tile.layer.cornerRadius = 6
        tile.layer.borderWidth = 1
        tile.layer.borderColor = UIColor.black.withAlphaComponent(0.06).cgColor
        tile.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: tile.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: tile.bottomAnchor, constant: -8)
        ])
        return tile
    }

    private func makeBadge(_ text: String, color: UIColor, textColor: UIColor) -> UILabel {
        let label = PaddedLabel(horizontalInset: 8, verticalInset: 4)
        label.text = text
        label.textColor = textColor
        label.font = .systemFont(ofSize: 11, weight: .black)
        label.backgroundColor = color
        label.layer.cornerRadius = 10
        label.layer.masksToBounds = true
        return label
    }

    private func wrapCard(_ content: UIView) -> UIView {
        let card = ActionCard(content: content)
        return card
    }

    private func applyPatientUpdate(field: String, value: EncodableValue) {
        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await StatCommAPI.shared.updatePatient(id: self.patientId, field: field, value: value)
                await MainActor.run {
                    self.render(response.patient)
                }
            } catch {
                AppDiagnostics.error("Patient update failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "update_patient",
                    "field": field,
                    "patient_id": "\(self.patientId)"
                ])
                await MainActor.run {
                    self.showEditError()
                }
            }
        }
    }

    @objc private func editPriority() {
        let alert = UIAlertController(title: "Priority", message: nil, preferredStyle: .actionSheet)
        [1, 2, 3].forEach { priority in
            alert.addAction(UIAlertAction(title: "Priority \(priority)", style: .default) { [weak self] _ in
                self?.applyPatientUpdate(field: "priority", value: .int(priority))
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func editAge() {
        let editor = AgeEditViewController(
            ageText: currentPatient?.age ?? "",
            gender: currentPatient?.gender ?? "Other"
        ) { [weak self] value, unit, gender in
            self?.applyPatientUpdate(field: "demographics", value: .demographics(age: value, ageUnit: unit, gender: gender))
        }
        present(UINavigationController(rootViewController: editor), animated: true)
    }

    @objc private func editHospital() {
        loadPatientCreateOptions { [weak self] options in
            guard let self else { return }
            let alert = UIAlertController(title: "Hospital", message: nil, preferredStyle: .actionSheet)
            options.teams.hospitals.forEach { hospital in
                alert.addAction(UIAlertAction(title: hospital.name, style: .default) { [weak self] _ in
                    self?.applyPatientUpdate(field: "hospital", value: .int(hospital.id))
                })
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            self.present(alert, animated: true)
        }
    }

    @objc private func editComplaint() {
        loadPatientCreateOptions { [weak self] options in
            guard let self else { return }
            let alert = UIAlertController(title: "Chief Complaint", message: nil, preferredStyle: .actionSheet)
            options.complaints.forEach { complaint in
                alert.addAction(UIAlertAction(title: complaint.name, style: .default) { [weak self] _ in
                    self?.applyPatientUpdate(field: "complaint", value: .int(complaint.id))
                })
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            self.present(alert, animated: true)
        }
    }

    @objc private func editRoom() {
        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.fetchBedBoard()
                await MainActor.run {
                    self?.presentRoomPicker(response.beds)
                }
            } catch {
                AppDiagnostics.error("Room options load failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "load_room_options",
                    "patient_id": "\(self?.patientId ?? 0)"
                ])
                await MainActor.run {
                    self?.showEditError()
                }
            }
        }
    }

    private func presentRoomPicker(_ rooms: [BedBoardBed]) {
        guard !rooms.isEmpty else {
            showEditError()
            return
        }

        let alert = UIAlertController(title: "Room", message: nil, preferredStyle: .actionSheet)
        rooms.forEach { room in
            alert.addAction(UIAlertAction(title: room.name, style: .default) { [weak self] _ in
                self?.applyPatientUpdate(field: "room", value: .int(room.id))
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func editStatus() {
        let options = [
            (0, "With Patient"),
            (1, "Transporting"),
            (2, "At Hospital"),
            (3, "In Room"),
            (4, "Completed")
        ]
        let alert = UIAlertController(title: "Status", message: nil, preferredStyle: .actionSheet)
        options.forEach { status in
            alert.addAction(UIAlertAction(title: status.1, style: .default) { [weak self] _ in
                self?.applyPatientUpdate(field: "status", value: .int(status.0))
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func editAlerts() {
        guard let patient = currentPatient else { return }
        var trauma = patient.alerts.contains("Trauma")
        var stroke = patient.alerts.contains("Stroke")
        var cardiac = patient.alerts.contains("Cardiac")

        let alert = UIAlertController(title: "Alerts", message: "Tap each alert to toggle it, then save.", preferredStyle: .actionSheet)
        func title(_ name: String, _ enabled: Bool) -> String { "\(enabled ? "✓ " : "")\(name)" }

        alert.addAction(UIAlertAction(title: title("Trauma", trauma), style: .default) { [weak self] _ in
            trauma.toggle()
            self?.applyPatientUpdate(field: "alerts", value: .alerts(trauma: trauma, stroke: stroke, cardiac: cardiac))
        })
        alert.addAction(UIAlertAction(title: title("Stroke", stroke), style: .default) { [weak self] _ in
            stroke.toggle()
            self?.applyPatientUpdate(field: "alerts", value: .alerts(trauma: trauma, stroke: stroke, cardiac: cardiac))
        })
        alert.addAction(UIAlertAction(title: title("Cardiac", cardiac), style: .default) { [weak self] _ in
            cardiac.toggle()
            self?.applyPatientUpdate(field: "alerts", value: .alerts(trauma: trauma, stroke: stroke, cardiac: cardiac))
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func editNarrative() {
        showTextEdit(title: "Narrative", text: currentPatient?.narrative ?? "") { [weak self] text in
            self?.applyPatientUpdate(field: "narrative", value: .string(text))
        }
    }

    private func editList(field: String, title: String, current: [String]) {
        loadPatientCreateOptions { [weak self] options in
            self?.presentListEdit(field: field, title: title, current: current, options: options)
        }
    }

    private func loadPatientCreateOptions(completion: @escaping (PatientCreateOptionsResponse) -> Void) {
        if let options = patientCreateOptions {
            completion(options)
            return
        }

        Task { [weak self] in
            do {
                let options = try await StatCommAPI.shared.fetchPatientCreateOptions()
                await MainActor.run {
                    self?.patientCreateOptions = options
                    completion(options)
                }
            } catch {
                AppDiagnostics.error("Patient edit options load failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "load_edit_options"
                ])
                await MainActor.run {
                    self?.showEditError()
                }
            }
        }
    }

    private func presentListEdit(field: String, title: String, current: [String], options: PatientCreateOptionsResponse) {
        let values: [String]
        let pickerTitle: String

        switch field {
        case "associatedSymptoms":
            values = options.associatedSymptoms
            pickerTitle = "Associated Symptoms"
        case "interventions":
            values = options.interventions
            pickerTitle = "Interventions"
        default:
            showTextEdit(title: title, text: current.joined(separator: ", ")) { [weak self] text in
                let values = text
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                self?.applyPatientUpdate(field: field, value: .stringArray(values))
            }
            return
        }

        let picker = SearchMultiSelectViewController(title: pickerTitle, values: values, selected: current) { [weak self] values in
            self?.applyPatientUpdate(field: field, value: .stringArray(values))
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    private func showTextEdit(title: String, text: String, onSave: @escaping (String) -> Void) {
        let editor = TextEditViewController(title: title, text: text, onSave: onSave)
        let nav = UINavigationController(rootViewController: editor)
        present(nav, animated: true)
    }

    @objc private func addVitalsTapped() {
        let editor = VitalsEditViewController { [weak self] vitals in
            self?.saveVitals(vitals)
        }
        let nav = UINavigationController(rootViewController: editor)
        present(nav, animated: true)
    }

    private func saveVitals(_ vitals: NewVitals) {
        Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await StatCommAPI.shared.addVitals(patientId: self.patientId, vitals: vitals)
                await MainActor.run {
                    self.render(response.patient)
                }
            } catch {
                AppDiagnostics.error("Patient vitals save failed", error: error, context: [
                    "screen": "patient_detail",
                    "action": "add_vitals",
                    "patient_id": "\(self.patientId)"
                ])
                await MainActor.run {
                    self.showEditError()
                }
            }
        }
    }

    private func showEditError() {
        let alert = UIAlertController(title: "Unable to Save", message: "This patient could not be updated right now.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func priorityColor(for priority: Int) -> UIColor {
        switch priority {
        case 1: return AppTheme.danger
        case 2: return AppTheme.warning
        case 3: return AppTheme.success
        default: return .systemGray
        }
    }

    private func statusColor(for status: Int) -> UIColor {
        switch status {
        case 0: return AppTheme.warning
        case 1: return AppTheme.danger
        case 2, 3: return AppTheme.success
        default: return .systemGray
        }
    }
}

private struct EditRow {
    let label: String
    let value: String
    let action: (() -> Void)?

    init(_ label: String, _ value: String, _ action: (() -> Void)?) {
        self.label = label
        self.value = value
        self.action = action
    }
}

private final class ActionCard: UIView {
    var action: (() -> Void)? {
        didSet {
            isUserInteractionEnabled = action != nil
            backgroundColor = action == nil ? AppTheme.cardBackground : UIColor(red: 0.985, green: 0.990, blue: 1.000, alpha: 1)
        }
    }

    init(content: UIView, inset: CGFloat = 12, showsBorder: Bool = true) {
        super.init(frame: .zero)
        backgroundColor = AppTheme.cardBackground
        layer.cornerRadius = 8
        layer.borderWidth = showsBorder ? 1 : 0
        layer.borderColor = showsBorder ? UIColor.black.withAlphaComponent(0.08).cgColor : UIColor.clear.cgColor
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            content.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        action?()
    }
}

private final class TextEditViewController: UIViewController {
    private let editTitle: String
    private let initialText: String
    private let onSave: (String) -> Void
    private let textView = UITextView()

    init(title: String, text: String, onSave: @escaping (String) -> Void) {
        self.editTitle = title
        self.initialText = text
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = editTitle
        AppTheme.applyContentBase(to: view)
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))

        textView.text = initialText
        textView.font = .systemFont(ofSize: 16, weight: .regular)
        textView.backgroundColor = AppTheme.cardBackground
        textView.layer.cornerRadius = 8
        textView.layer.borderWidth = 1
        textView.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            textView.heightAnchor.constraint(equalToConstant: 220)
        ])

        textView.becomeFirstResponder()
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func saveTapped() {
        onSave(textView.text.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss(animated: true)
    }
}

private final class AgeEditViewController: UIViewController {
    private let initialAgeText: String
    private let initialGender: String
    private let onSave: (Int, String, String) -> Void
    private let valueField = UITextField()
    private let unitButton = UIButton(type: .system)
    private let genderButton = UIButton(type: .system)
    private var selectedUnit = "years"
    private var selectedGender = "Other"
    private let units = ["years", "months", "days"]
    private let genders = ["Male", "Female", "Other"]

    init(ageText: String, gender: String, onSave: @escaping (Int, String, String) -> Void) {
        self.initialAgeText = ageText
        self.initialGender = gender
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Age"
        AppTheme.applyContentBase(to: view)
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))
        configureInitialValue()
        configureLayout()
        valueField.becomeFirstResponder()
    }

    private func configureInitialValue() {
        let parts = initialAgeText.lowercased().split(separator: " ")
        valueField.text = parts.first.map(String.init)?.filter { $0.isNumber } ?? ""

        if let unit = parts.dropFirst().first.map(String.init) {
            if unit.hasPrefix("month") {
                selectedUnit = "months"
            } else if unit.hasPrefix("day") {
                selectedUnit = "days"
            } else {
                selectedUnit = "years"
            }
        }

        selectedGender = genders.first(where: { $0.caseInsensitiveCompare(initialGender) == .orderedSame }) ?? "Other"
    }

    private func configureLayout() {
        valueField.keyboardType = .numberPad
        valueField.borderStyle = .roundedRect
        valueField.font = .systemFont(ofSize: 20, weight: .semibold)
        valueField.placeholder = "Age"

        configureUnitMenu()
        configureGenderMenu()

        let valueStack = fieldStack(title: "Value", view: valueField)
        let unitStack = fieldStack(title: "Unit", view: unitButton)
        let genderStack = fieldStack(title: "Gender", view: genderButton)

        let stack = UIStackView(arrangedSubviews: [valueStack, unitStack, genderStack])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 18)
        ])
    }

    private func fieldStack(title: String, view fieldView: UIView) -> UIStackView {
        let label = UILabel()
        label.text = title
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 13, weight: .bold)

        let stack = UIStackView(arrangedSubviews: [label, fieldView])
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }

    private func configureUnitMenu() {
        styleMenuButton(unitButton)
        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        configuration.title = selectedUnit.capitalized
        unitButton.configuration = configuration
        unitButton.menu = UIMenu(children: units.map { unit in
            UIAction(title: unit.capitalized, state: unit == selectedUnit ? .on : .off) { [weak self] _ in
                self?.selectedUnit = unit
                self?.configureUnitMenu()
            }
        })
        unitButton.showsMenuAsPrimaryAction = true
    }

    private func configureGenderMenu() {
        styleMenuButton(genderButton)
        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        configuration.title = selectedGender
        genderButton.configuration = configuration
        genderButton.menu = UIMenu(children: genders.map { gender in
            UIAction(title: gender, state: gender == selectedGender ? .on : .off) { [weak self] _ in
                self?.selectedGender = gender
                self?.configureGenderMenu()
            }
        })
        genderButton.showsMenuAsPrimaryAction = true
    }

    private func styleMenuButton(_ button: UIButton) {
        button.contentHorizontalAlignment = .left
        button.layer.cornerRadius = 6
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.systemGray4.cgColor
        button.backgroundColor = .secondarySystemBackground
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func saveTapped() {
        guard let value = Int(valueField.text ?? ""), value >= 0, value <= 130 else {
            valueField.layer.borderColor = AppTheme.danger.cgColor
            valueField.layer.borderWidth = 1
            return
        }

        onSave(value, selectedUnit, selectedGender)
        dismiss(animated: true)
    }
}

private final class ImagePreviewViewController: UIViewController, UIScrollViewDelegate {
    private let urlString: String
    private let scrollView = UIScrollView()
    private let imageView = AuthenticatedImageView()

    init(urlString: String) {
        self.urlString = urlString
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Image"
        view.backgroundColor = .black
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Close", style: .plain, target: self, action: #selector(closeTapped))
        navigationController?.navigationBar.tintColor = .white
        configureImageView()
        imageView.load(urlString: urlString)
    }

    private func configureImageView() {
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 4
        scrollView.delegate = self
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }
}

private final class VitalsEditViewController: UIViewController {
    private let onSave: (NewVitals) -> Void
    private let hrField = UITextField()
    private let rrField = UITextField()
    private let bpSysField = UITextField()
    private let bpDiaField = UITextField()
    private let spo2Field = UITextField()
    private let oxygenButton = UIButton(type: .system)
    private var selectedOxygen = "Room Air"

    private let oxygenOptions = [
        ("Room Air", "Room Air"),
        ("NC", "Cannula"),
        ("NRB", "Non-Rebreather"),
        ("Vent", "Vent"),
        ("NIPPV", "CPAP/BIPAP")
    ]

    init(onSave: @escaping (NewVitals) -> Void) {
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Add Vitals"
        AppTheme.applyContentBase(to: view)
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))
        configureLayout()
    }

    private func configureLayout() {
        let fields = [
            makeFieldRow(title: "HR", field: hrField),
            makeFieldRow(title: "RR", field: rrField),
            makeFieldRow(title: "BP Sys", field: bpSysField),
            makeFieldRow(title: "BP Dia", field: bpDiaField),
            makeFieldRow(title: "SpO2", field: spo2Field),
            makeOxygenRow()
        ]

        let stack = UIStackView(arrangedSubviews: fields)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16)
        ])
    }

    private func makeFieldRow(title: String, field: UITextField) -> UIView {
        let label = UILabel()
        label.text = title
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 13, weight: .bold)

        field.keyboardType = .numberPad
        field.borderStyle = .roundedRect
        field.font = .systemFont(ofSize: 16, weight: .regular)

        let row = UIStackView(arrangedSubviews: [label, field])
        row.axis = .vertical
        row.spacing = 5
        return row
    }

    private func makeOxygenRow() -> UIView {
        let label = UILabel()
        label.text = "Oxygen"
        label.textColor = AppTheme.secondaryText
        label.font = .systemFont(ofSize: 13, weight: .bold)

        oxygenButton.contentHorizontalAlignment = .left
        oxygenButton.layer.cornerRadius = 6
        oxygenButton.layer.borderWidth = 1
        oxygenButton.layer.borderColor = UIColor.systemGray4.cgColor
        oxygenButton.backgroundColor = .secondarySystemBackground
        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        oxygenButton.configuration = configuration
        configureOxygenMenu()

        let row = UIStackView(arrangedSubviews: [label, oxygenButton])
        row.axis = .vertical
        row.spacing = 5
        return row
    }

    private func configureOxygenMenu() {
        oxygenButton.setTitle("Room Air", for: .normal)
        oxygenButton.menu = UIMenu(children: oxygenOptions.map { option in
            UIAction(title: option.1, state: option.0 == selectedOxygen ? .on : .off) { [weak self] _ in
                self?.selectedOxygen = option.0
                self?.oxygenButton.setTitle(option.1, for: .normal)
                self?.configureOxygenMenu()
            }
        })
        oxygenButton.showsMenuAsPrimaryAction = true
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func saveTapped() {
        onSave(NewVitals(
            hr: Int(hrField.text ?? "") ?? 0,
            rr: Int(rrField.text ?? "") ?? 0,
            bpSys: Int(bpSysField.text ?? "") ?? 0,
            bpDia: Int(bpDiaField.text ?? "") ?? 0,
            spo2: Int(spo2Field.text ?? "") ?? 0,
            o2Delivery: selectedOxygen
        ))
        dismiss(animated: true)
    }
}

extension PatientDetailViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        sendChatTapped()
        return true
    }
}

extension PatientDetailViewController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)

        guard let provider = results.first?.itemProvider else { return }
        guard provider.canLoadObject(ofClass: UIImage.self) else {
            showUploadError("Please choose a standard image.")
            return
        }

        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            guard let self, let image = object as? UIImage else {
                DispatchQueue.main.async {
                    self?.showUploadError("That image could not be loaded.")
                }
                return
            }

            DispatchQueue.main.async {
                self.uploadMediaImage(image)
            }
        }
    }
}

extension PatientDetailViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        picker.dismiss(animated: true)

        guard let image = info[.originalImage] as? UIImage else {
            showUploadError("That photo could not be loaded.")
            return
        }

        uploadMediaImage(image)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

private final class AuthenticatedImageView: UIImageView {
    private var task: URLSessionDataTask?
    private var currentURLString: String?

    func load(urlString: String) {
        currentURLString = urlString
        image = nil
        task?.cancel()

        guard let url = URL(string: urlString) else { return }

        var request = URLRequest(url: url)
        if let token = SecureStore.loginToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        task = URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let data, let image = UIImage(data: data) else { return }

            DispatchQueue.main.async {
                guard self?.currentURLString == urlString else { return }
                self?.image = image
            }
        }
        task?.resume()
    }
}
