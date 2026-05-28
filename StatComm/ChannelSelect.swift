import UIKit

struct RadioChannel: Codable {
    let id: Int
    let name: String
    let displayName: String
}

protocol ChannelSelectDelegate: AnyObject {
    func didSelectChannel(name: String)
    func didConnectToDefaultChannel(name: String)
    func didDisconnect()
}

class ChannelSelect: UIViewController, UITableViewDelegate, UITableViewDataSource {

    weak var delegate: ChannelSelectDelegate?

    @IBOutlet weak var connectButton: UIButton!
    @IBOutlet weak var tableView: UITableView!

    var channels: [RadioChannel] = []

    var selectedChannelId: Int {
        let id = UserDefaults.standard.integer(forKey: "radioChannel")
        return id > 0 ? id : -1
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyBase(to: view)
        tableView.backgroundColor = AppTheme.panel
        tableView.separatorColor = UIColor.white.withAlphaComponent(0.10)
        tableView.layer.cornerRadius = 12
        tableView.layer.masksToBounds = true
        tableView.delegate = self
        tableView.dataSource = self
        fetchChannels()
        updateConnectButtonUI()
        addGrabberBar()
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleConnectionStateChange(_:)),
            name: Notification.Name("LiveKitConnectionStateChanged"),
            object: nil
        )

    }

    // MARK: - Networking

    func fetchChannels() {
        guard let token = SecureStore.loginToken,
              let url = URL(string: "https://app.statcomm.net/api/radio-channels") else {
            print("❌ Invalid URL or token")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        URLSession.shared.dataTask(with: request) { data, _, error in
            if let data = data {
                do {
                    let decoded = try JSONDecoder().decode([RadioChannel].self, from: data)
                    DispatchQueue.main.async {
                        self.channels = decoded
                        self.tableView.reloadData()
                    }
                } catch {
                    print("❌ Failed to decode channels: \(error)")
                }
            } else if let error = error {
                print("❌ Network error: \(error)")
            }
        }.resume()
    }

    // MARK: - Table View

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return channels.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let channel = channels[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "ChannelCell") ?? UITableViewCell(style: .default, reuseIdentifier: "ChannelCell")
        cell.textLabel?.text = channel.displayName
        cell.textLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        cell.textLabel?.textColor = AppTheme.text
        cell.backgroundColor = AppTheme.panel
        cell.tintColor = AppTheme.primary

        let isConnected = StatCommAPI.shared.room?.connectionState == .connected
        let isSelectedChannel = (channel.id == selectedChannelId)

        cell.accessoryType = (isConnected && isSelectedChannel) ? .checkmark : .none
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let selectedChannel = channels[indexPath.row]
        if selectedChannel.id == selectedChannelId {
            print("ℹ️ Channel already selected")
            return
        }

        for visibleCell in tableView.visibleCells {
            visibleCell.accessoryType = .none
        }

        tableView.cellForRow(at: indexPath)?.accessoryType = .checkmark
        connectToChannel(channel: selectedChannel)
    }

    // MARK: - Connect/Disconnect

    func connectToChannel(channel: RadioChannel) {
        if channel.id == selectedChannelId {
            print("ℹ️ Already connected to \(channel.name)")
            return
        }

        Task {
            print("🔁 Switching to channel: \(channel.displayName)")
            await StatCommAPI.shared.disconnectFromLiveKit()

            await StatCommAPI.shared.connectToLiveKit(
                channelId: channel.name,
                onConnected: { chan in
                    UserDefaults.standard.set(true, forKey: "liveKitWasManuallyConnected")
                    print("✅ Connected to LiveKit: \(chan ?? "Unknown")")

                    UserDefaults.standard.set(channel.id, forKey: "radioChannel")

                    DispatchQueue.main.async {
                        self.delegate?.didSelectChannel(name: channel.displayName)
                        self.updateConnectButtonUI()
                        self.dismiss(animated: true)
                    }
                },
                onFailure: {
                    print("❌ Failed to connect to LiveKit")
                }
            )
        }
    }

    @IBAction func connectButtonTapped(_ sender: Any) {
        if StatCommAPI.shared.room?.connectionState == .connected {
            // 🔴 Disconnect
            Task {
                StatCommAPI.shared.shouldBeConnectedToLiveKit = false
                await StatCommAPI.shared.disconnectFromLiveKit()

                // ❌ REMOVE THIS LINE — it breaks reconnect:
                // UserDefaults.standard.removeObject(forKey: "radioChannel")

                UserDefaults.standard.set(false, forKey: "liveKitWasManuallyConnected")

                DispatchQueue.main.async {
                    self.delegate?.didDisconnect()
                    self.updateConnectButtonUI()
                    self.tableView.reloadData()
                    self.dismiss(animated: true)
                }
            }
        } else {
            // 🟢 Connect to default
            Task {
                StatCommAPI.shared.shouldBeConnectedToLiveKit = true
                await StatCommAPI.shared.connectToLiveKit(
                    onConnected: { chan in
                        UserDefaults.standard.set(true, forKey: "liveKitWasManuallyConnected")
                        DispatchQueue.main.async {
                            self.delegate?.didConnectToDefaultChannel(name: chan ?? "Unknown")
                            self.updateConnectButtonUI()
                            self.tableView.reloadData()
                            self.dismiss(animated: true)
                        }
                    },
                    onFailure: {
                        print("❌ Failed to connect to default channel")
                    }
                )
            }
        }
    }

    func updateConnectButtonUI() {
        let isConnected = (StatCommAPI.shared.room?.connectionState == .connected) ?? false
        print("🔄 Updating button — isConnected: \(isConnected)")

        connectButton.configuration = nil

        connectButton.setTitle(isConnected ? "DISCONNECT" : "CONNECT", for: .normal)
        connectButton.setTitleColor(.white, for: .normal)
        connectButton.backgroundColor = isConnected ? AppTheme.danger : AppTheme.primary
        connectButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        connectButton.layer.cornerRadius = 10
        connectButton.layer.masksToBounds = true
        connectButton.layer.borderWidth = 0
        connectButton.tintColor = .clear
    }
    
    func addGrabberBar() {
        let grabber = UIView()
        grabber.translatesAutoresizingMaskIntoConstraints = false
        grabber.backgroundColor = UIColor.systemGray3
        grabber.layer.cornerRadius = 3
        view.addSubview(grabber)

        NSLayoutConstraint.activate([
            grabber.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            grabber.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            grabber.widthAnchor.constraint(equalToConstant: 40),
            grabber.heightAnchor.constraint(equalToConstant: 5)
        ])
    }
    
    @objc func handleConnectionStateChange(_ notification: Notification) {
        DispatchQueue.main.async {
            self.updateConnectButtonUI()
            self.tableView.reloadData()
        }
    }
}
