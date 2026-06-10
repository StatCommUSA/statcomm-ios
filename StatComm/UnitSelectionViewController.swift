import UIKit

extension Notification.Name {
    static let unitAssignmentDidChange = Notification.Name("unitAssignmentDidChange")
}

final class UnitSelectionViewController: UIViewController {
    var isRequired = false
    var onAssigned: (() -> Void)?

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let messageLabel = UILabel()
    private let shiftControl = UISegmentedControl(items: ["8h", "12h", "24h"])
    private let saveButton = UIButton(type: .system)
    private var units: [UnitOption] = []
    private var selectedUnitId: Int?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Select Unit"
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
        loadUnits()
    }

    private func configureNavigation() {
        if !isRequired {
            navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        }
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        messageLabel.text = "Choose your assigned EMS unit."
        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center

        shiftControl.selectedSegmentIndex = 1

        AppTheme.stylePrimaryButton(saveButton, title: "Use Selected Unit")
        saveButton.isEnabled = false
        saveButton.alpha = 0.45
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)

        tableView.backgroundColor = .clear
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.dataSource = self
        tableView.delegate = self
        tableView.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureLayout() {
        let headerStack = UIStackView(arrangedSubviews: [messageLabel, shiftControl, saveButton])
        headerStack.axis = .vertical
        headerStack.spacing = 12
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(headerStack)
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            headerStack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            headerStack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            headerStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            saveButton.heightAnchor.constraint(equalToConstant: 44),

            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: 12),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func loadUnits() {
        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.fetchUnitOptions()
                await MainActor.run {
                    self?.units = response.units
                    self?.selectedUnitId = response.currentUnitId
                    if let currentUnitId = response.currentUnitId,
                       let unit = response.units.first(where: { $0.id == currentUnitId }) {
                        UserDefaults.standard.set(unit.name, forKey: "userAttachedUnitName")
                    }
                    self?.tableView.reloadData()
                    self?.refreshSaveButton()
                }
            } catch {
                await MainActor.run {
                    self?.messageLabel.text = "Unable to load your available units."
                }
            }
        }
    }

    @objc private func saveTapped() {
        guard let selectedUnitId else { return }
        saveButton.isEnabled = false
        saveButton.setTitle("Saving...", for: .normal)

        Task { [weak self] in
            do {
                _ = try await StatCommAPI.shared.assignUnit(unitId: selectedUnitId, shiftLength: self?.shiftLength ?? 12)
                await MainActor.run {
                    NotificationCenter.default.post(name: .unitAssignmentDidChange, object: nil)
                    self?.dismiss(animated: true) {
                        self?.onAssigned?()
                    }
                }
            } catch {
                await MainActor.run {
                    self?.saveButton.setTitle("Use Selected Unit", for: .normal)
                    self?.refreshSaveButton()
                    self?.showError("Unable to assign that unit. Please try again.")
                }
            }
        }
    }

    private var shiftLength: Int {
        [8, 12, 24][max(0, shiftControl.selectedSegmentIndex)]
    }

    private func refreshSaveButton() {
        let enabled = selectedUnitId != nil
        saveButton.isEnabled = enabled
        saveButton.alpha = enabled ? 1 : 0.45
    }

    private func showError(_ message: String) {
        let alert = UIAlertController(title: "Select Unit", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }
}

extension UnitSelectionViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        units.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let unit = units[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = unit.name
        content.secondaryText = unit.transportMethod
        cell.contentConfiguration = content
        cell.accessoryType = selectedUnitId == unit.id ? .checkmark : .none
        cell.tintColor = AppTheme.primary
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        selectedUnitId = units[indexPath.row].id
        tableView.reloadData()
        refreshSaveButton()
    }
}
