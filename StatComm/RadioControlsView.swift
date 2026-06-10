import UIKit

final class RadioControlsView: UIView {
    var onChannelTapped: (() -> Void)?

    private let radioPanel = UIControl()
    private let channelLabel = UILabel()
    private let speakerLabel = UILabel()
    private let statusDot = UIView()
    private let transmitButton = UIButton(type: .system)
    private var status = RadioService.shared.currentStatus
    private var isPttLatched = false
    private var suppressNextPttRelease = false
    private var currentPttPressStartedAt: TimeInterval?
    private var lastPttTapEndedAt: TimeInterval = 0
    private var lastPttTapDuration: TimeInterval = .greatestFiniteMagnitude
    private let doubleTapLatchWindow: TimeInterval = 0.36
    private let quickTapMaximumDuration: TimeInterval = 0.28

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureViews()
        configureLayout()
        updateUI()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRadioStatusChange(_:)),
            name: .radioStatusDidChange,
            object: nil
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureViews() {
        backgroundColor = .clear

        statusDot.layer.cornerRadius = 3.5
        statusDot.translatesAutoresizingMaskIntoConstraints = false

        radioPanel.backgroundColor = UIColor.white
        radioPanel.layer.cornerRadius = 13
        radioPanel.layer.borderWidth = 1
        radioPanel.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        radioPanel.layer.shadowColor = UIColor.black.cgColor
        radioPanel.layer.shadowOpacity = 0.08
        radioPanel.layer.shadowRadius = 8
        radioPanel.layer.shadowOffset = CGSize(width: 0, height: 3)
        radioPanel.addTarget(self, action: #selector(channelTapped), for: .touchUpInside)
        radioPanel.translatesAutoresizingMaskIntoConstraints = false

        channelLabel.textColor = AppTheme.darkText
        channelLabel.font = .systemFont(ofSize: 13, weight: .heavy)
        channelLabel.numberOfLines = 1
        channelLabel.lineBreakMode = .byTruncatingTail

        speakerLabel.textColor = AppTheme.secondaryText
        speakerLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        speakerLabel.numberOfLines = 1
        speakerLabel.lineBreakMode = .byTruncatingTail

        var transmitConfiguration = UIButton.Configuration.filled()
        transmitConfiguration.image = UIImage(systemName: "mic.fill")
        transmitConfiguration.title = nil
        transmitConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 11, leading: 11, bottom: 11, trailing: 11)
        transmitButton.configuration = transmitConfiguration
        transmitButton.layer.cornerRadius = 13
        transmitButton.layer.shadowColor = UIColor.black.cgColor
        transmitButton.layer.shadowOpacity = 0.12
        transmitButton.layer.shadowRadius = 10
        transmitButton.layer.shadowOffset = CGSize(width: 0, height: 4)
        transmitButton.addTarget(self, action: #selector(pttPressed), for: .touchDown)
        transmitButton.addTarget(self, action: #selector(pttReleased), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        transmitButton.translatesAutoresizingMaskIntoConstraints = false
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hitView = super.hitTest(point, with: event)
        return hitView === self ? nil : hitView
    }

    private func configureLayout() {
        addSubview(radioPanel)
        addSubview(transmitButton)

        let icon = UIImageView(image: UIImage(systemName: "antenna.radiowaves.left.and.right"))
        icon.tintColor = AppTheme.primary
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        let labelStack = UIStackView(arrangedSubviews: [channelLabel, speakerLabel])
        labelStack.axis = .vertical
        labelStack.spacing = 2
        labelStack.translatesAutoresizingMaskIntoConstraints = false

        radioPanel.addSubview(icon)
        radioPanel.addSubview(statusDot)
        radioPanel.addSubview(labelStack)

        NSLayoutConstraint.activate([
            radioPanel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            radioPanel.trailingAnchor.constraint(equalTo: transmitButton.leadingAnchor, constant: -10),
            radioPanel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            radioPanel.heightAnchor.constraint(equalToConstant: 54),

            icon.leadingAnchor.constraint(equalTo: radioPanel.leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: radioPanel.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),

            statusDot.widthAnchor.constraint(equalToConstant: 7),
            statusDot.heightAnchor.constraint(equalToConstant: 7),
            statusDot.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 9),
            statusDot.centerYAnchor.constraint(equalTo: radioPanel.centerYAnchor),

            labelStack.leadingAnchor.constraint(equalTo: statusDot.trailingAnchor, constant: 8),
            labelStack.trailingAnchor.constraint(equalTo: radioPanel.trailingAnchor, constant: -12),
            labelStack.centerYAnchor.constraint(equalTo: radioPanel.centerYAnchor),

            transmitButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            transmitButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            transmitButton.widthAnchor.constraint(equalToConstant: 58),
            transmitButton.heightAnchor.constraint(equalTo: radioPanel.heightAnchor)
        ])
    }

    @objc private func channelTapped() {
        onChannelTapped?()
    }

    @objc private func pttPressed() {
        let now = CACurrentMediaTime()

        if isPttLatched {
            isPttLatched = false
            suppressNextPttRelease = true
            currentPttPressStartedAt = now
            RadioService.shared.pttRelease()
            updateUI()
            return
        }

        let shouldLatch = isEMSUser
            && lastPttTapDuration <= quickTapMaximumDuration
            && now - lastPttTapEndedAt <= doubleTapLatchWindow

        currentPttPressStartedAt = now

        if shouldLatch {
            isPttLatched = true
            suppressNextPttRelease = true
        }

        RadioService.shared.pttPress()
        updateUI()
    }

    @objc private func pttReleased() {
        let now = CACurrentMediaTime()
        if let startedAt = currentPttPressStartedAt {
            lastPttTapDuration = now - startedAt
            lastPttTapEndedAt = now
        }
        currentPttPressStartedAt = nil

        if suppressNextPttRelease {
            suppressNextPttRelease = false
            return
        }

        guard !isPttLatched else { return }
        RadioService.shared.pttRelease()
    }

    @objc private func handleRadioStatusChange(_ notification: Notification) {
        guard let status = notification.userInfo?["status"] as? RadioStatus else { return }
        self.status = status
        if status.connection != .connected || !status.isTransmitting {
            isPttLatched = false
            suppressNextPttRelease = false
        }
        updateUI()
    }

    private func updateUI() {
        channelLabel.text = status.channelName
        speakerLabel.text = secondaryRadioText

        switch status.connection {
        case .connected:
            statusDot.backgroundColor = AppTheme.success
        case .connecting:
            statusDot.backgroundColor = AppTheme.warning
        case .failed:
            statusDot.backgroundColor = AppTheme.danger
        case .disconnected:
            statusDot.backgroundColor = AppTheme.mutedText
        }

        let isBlockedBySpeaker = status.connection == .connected && !status.canTransmit && status.speakingUserLabel != nil
        let shouldKeepActivePressStable = transmitButton.isTracking && status.isTransmitting && !isPttLatched

        if !shouldKeepActivePressStable {
            transmitButton.isEnabled = status.connection == .connected && status.canTransmit
            transmitButton.alpha = transmitButton.isEnabled || isBlockedBySpeaker ? 1 : 0.55

            var configuration = transmitButton.configuration ?? UIButton.Configuration.filled()
            configuration.baseBackgroundColor = transmitBackgroundColor(isBlockedBySpeaker: isBlockedBySpeaker)
            configuration.baseForegroundColor = .white
            configuration.image = UIImage(systemName: status.isTransmitting ? "mic.fill" : "mic")
            configuration.title = nil
            transmitButton.configuration = configuration
        }
    }

    private var secondaryRadioText: String {
        if status.isTransmitting {
            if isPttLatched {
                return "Transmit locked"
            }
            return "You are transmitting"
        }

        if let speaker = status.speakingUserLabel, status.connection == .connected {
            return "\(speaker) speaking"
        }

        switch status.connection {
        case .connected:
            return "Ready to transmit"
        case .connecting:
            return "Connecting"
        case .failed:
            return status.errorMessage ?? "Radio unavailable"
        case .disconnected:
            return "Radio disconnected"
        }
    }

    private func transmitBackgroundColor(isBlockedBySpeaker: Bool) -> UIColor {
        if status.isTransmitting {
            return AppTheme.danger
        }

        if isBlockedBySpeaker {
            return UIColor(red: 0.42, green: 0.46, blue: 0.52, alpha: 1)
        }

        return AppTheme.primary
    }

    private var isEMSUser: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")?.lowercased() ?? ""
        return role == "paramedic" || role == "paramedic administrator"
    }

}

final class RadioChannelSelectViewController: UIViewController {
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let connectButton = UIButton(type: .system)
    private let messageLabel = UILabel()
    private var channels: [RadioChannel] = []
    private var selectedChannel: RadioChannel?
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Radio Channel"
        AppTheme.applyContentBase(to: view)
        configureViews()
        configureLayout()
        loadChannels()
    }

    private func configureViews() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "xmark"),
            style: .plain,
            target: self,
            action: #selector(closeTapped)
        )

        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = AppTheme.contentBackground
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "ChannelCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.text = "Loading channels."
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        AppTheme.stylePrimaryButton(connectButton, title: "Connect")
        connectButton.addTarget(self, action: #selector(connectTapped), for: .touchUpInside)
        connectButton.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureLayout() {
        view.addSubview(tableView)
        view.addSubview(messageLabel)
        view.addSubview(connectButton)

        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: connectButton.topAnchor, constant: -12),

            messageLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor),
            messageLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            messageLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),

            connectButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            connectButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            connectButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            connectButton.heightAnchor.constraint(equalToConstant: 46)
        ])
    }

    private func loadChannels() {
        guard !isLoading else { return }
        isLoading = true
        messageLabel.isHidden = false

        Task {
            do {
                let channels = try await StatCommAPI.shared.fetchRadioChannels()
                await MainActor.run {
                    self.channels = channels
                    self.selectedChannel = channels.first(where: { $0.id == UserDefaults.standard.integer(forKey: "radioChannel") }) ?? channels.first
                    self.messageLabel.isHidden = !channels.isEmpty
                    self.messageLabel.text = channels.isEmpty ? "No channels are available." : ""
                    self.tableView.reloadData()
                    self.updateConnectButton()
                    self.isLoading = false
                }
            } catch {
                AppDiagnostics.error("Radio channel list load failed", error: error, context: [
                    "screen": "radio",
                    "action": "load_channels"
                ])
                await MainActor.run {
                    self.messageLabel.text = "Unable to load channels."
                    self.isLoading = false
                }
            }
        }
    }

    private func updateConnectButton() {
        let isDisconnectingSelectedChannel = isSelectedConnectedChannel
        let canConnect = selectedChannel?.canConnect ?? true
        connectButton.isEnabled = isDisconnectingSelectedChannel || canConnect
        connectButton.alpha = connectButton.isEnabled ? 1 : 0.55
        connectButton.backgroundColor = isDisconnectingSelectedChannel ? AppTheme.danger : AppTheme.primary
        connectButton.setTitle(isDisconnectingSelectedChannel ? "Disconnect" : "Connect", for: .normal)
    }

    private var isSelectedConnectedChannel: Bool {
        guard RadioService.shared.currentStatus.connection == .connected else { return false }
        return selectedChannel?.id == UserDefaults.standard.integer(forKey: "radioChannel")
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    @objc private func connectTapped() {
        if isSelectedConnectedChannel {
            Task {
                await RadioService.shared.disconnect()
                await MainActor.run { self.dismiss(animated: true) }
            }
            return
        }

        guard let selectedChannel else {
            Task {
                await RadioService.shared.connectToStoredChannel()
                await MainActor.run { self.dismiss(animated: true) }
            }
            return
        }

        guard selectedChannel.canConnect else { return }

        Task {
            await RadioService.shared.disconnect(manual: false)
            await RadioService.shared.connect(to: selectedChannel)
            await MainActor.run { self.dismiss(animated: true) }
        }
    }
}

extension RadioChannelSelectViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        channels.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "Channels"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let channel = channels[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "ChannelCell", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = channel.displayName
        content.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
        content.textProperties.color = channel.canConnect ? AppTheme.darkText : AppTheme.mutedText
        content.secondaryText = channel.canConnect ? nil : "Not available for your account"
        content.secondaryTextProperties.color = AppTheme.mutedText
        content.secondaryTextProperties.font = .systemFont(ofSize: 12, weight: .medium)
        cell.contentConfiguration = content
        cell.tintColor = AppTheme.primary
        cell.accessoryType = channel.id == selectedChannel?.id ? .checkmark : .none
        cell.selectionStyle = channel.canConnect ? .default : .none
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let channel = channels[indexPath.row]
        selectedChannel = channel
        tableView.reloadData()
        updateConnectButton()

        guard channel.canConnect else { return }
    }
}
