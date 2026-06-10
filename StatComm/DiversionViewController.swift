import UIKit

final class DiversionViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let messageLabel = UILabel()
    private var diversions: [DiversionHospital] = []
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = nil
        AppTheme.applyContentBase(to: view)
        AccountMenu.install(on: self)
        configureNavigationAppearance()
        configureViews()
        configureLayout()
        loadDiversion(showLoading: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadDiversion()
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

    private func loadDiversion(showLoading: Bool = false) {
        guard !isLoading else { return }
        isLoading = true

        if showLoading {
            showMessage("Loading diversion status...")
        }

        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.fetchDiversion()
                await MainActor.run {
                    self?.isLoading = false
                    self?.diversions = response.diversions
                    self?.render()
                }
            } catch {
                await MainActor.run {
                    self?.isLoading = false
                    self?.showMessage("Unable to load diversion status right now.")
                }
            }
        }
    }

    private func render() {
        clearContent()

        if diversions.isEmpty {
            showMessage("No diversion records found.")
            return
        }

        contentStack.addArrangedSubview(makeSummaryHeader())
        diversions.forEach { diversion in
            contentStack.addArrangedSubview(DiversionCardView(diversion: diversion) { [weak self] service in
                self?.edit(service: service, in: diversion)
            })
        }
    }

    private func makeSummaryHeader() -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = "Current Hospital Service Status"
        titleLabel.textColor = AppTheme.darkText
        titleLabel.font = .systemFont(ofSize: 16, weight: .heavy)

        let subtitleLabel = UILabel()
        subtitleLabel.text = "Services marked on diversion are highlighted for quick scanning."
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        subtitleLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        stack.axis = .vertical
        stack.spacing = 3
        return stack
    }

    private func edit(service: DiversionService, in diversion: DiversionHospital) {
        guard service.editable else { return }

        let alert = UIAlertController(title: service.label, message: diversion.teamName, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Available", style: .default) { [weak self] _ in
            self?.update(diversion: diversion, service: service, value: 1)
        })
        alert.addAction(UIAlertAction(title: "On Diversion", style: .destructive) { [weak self] _ in
            self?.update(diversion: diversion, service: service, value: 2)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func update(diversion: DiversionHospital, service: DiversionService, value: Int) {
        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.updateDiversion(
                    diversionId: diversion.id,
                    field: service.field,
                    value: value
                )
                await MainActor.run {
                    guard let self else { return }
                    if let index = self.diversions.firstIndex(where: { $0.id == response.diversion.id }) {
                        self.diversions[index] = response.diversion
                    }
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self?.showUpdateError()
                }
            }
        }
    }

    private func showUpdateError() {
        let alert = UIAlertController(title: "Unable to Update", message: "That diversion status could not be changed right now.", preferredStyle: .alert)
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

private final class DiversionCardView: UIView {
    private let diversion: DiversionHospital
    private let onServiceTap: (DiversionService) -> Void

    init(diversion: DiversionHospital, onServiceTap: @escaping (DiversionService) -> Void) {
        self.diversion = diversion
        self.onServiceTap = onServiceTap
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
        let nameLabel = UILabel()
        nameLabel.text = diversion.teamName
        nameLabel.textColor = AppTheme.darkText
        nameLabel.font = .systemFont(ofSize: 16, weight: .heavy)
        nameLabel.numberOfLines = 1

        let regionLabel = UILabel()
        regionLabel.text = diversion.region
        regionLabel.textColor = AppTheme.secondaryText
        regionLabel.font = .systemFont(ofSize: 12, weight: .semibold)

        let header = UIStackView(arrangedSubviews: [nameLabel, regionLabel])
        header.axis = .vertical
        header.spacing = 3

        let servicesStack = UIStackView()
        servicesStack.axis = .vertical
        servicesStack.spacing = 7

        stride(from: 0, to: diversion.services.count, by: 2).forEach { index in
            let first = makeServiceTile(diversion.services[index])
            let second = index + 1 < diversion.services.count
                ? makeServiceTile(diversion.services[index + 1])
                : UIView()

            let row = UIStackView(arrangedSubviews: [first, second])
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 7
            servicesStack.addArrangedSubview(row)
        }

        let stack = UIStackView(arrangedSubviews: [header, servicesStack])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        ])
    }

    private func makeServiceTile(_ service: DiversionService) -> UIView {
        let label = UILabel()
        label.text = service.label
        label.textColor = tileTextColor(service.status)
        label.font = .systemFont(ofSize: 12, weight: .black)

        let status = UILabel()
        status.text = service.statusLabel
        status.textColor = tileTextColor(service.status)
        status.font = .systemFont(ofSize: 11, weight: .bold)
        status.numberOfLines = 1

        let stack = UIStackView(arrangedSubviews: [label, status])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false

        let tile = ServiceTileView(service: service, action: onServiceTap)
        tile.backgroundColor = tileBackground(service.status)
        tile.layer.cornerRadius = 8
        tile.layer.borderWidth = 1
        tile.layer.borderColor = tileBorder(service.status).cgColor
        tile.addSubview(stack)

        NSLayoutConstraint.activate([
            tile.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
            stack.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -9),
            stack.centerYAnchor.constraint(equalTo: tile.centerYAnchor)
        ])

        return tile
    }

    private func tileBackground(_ status: Int) -> UIColor {
        switch status {
        case 1: return UIColor(red: 0.88, green: 0.96, blue: 0.91, alpha: 1)
        case 2: return UIColor(red: 0.99, green: 0.89, blue: 0.89, alpha: 1)
        default: return UIColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 1)
        }
    }

    private func tileBorder(_ status: Int) -> UIColor {
        switch status {
        case 1: return UIColor(red: 0.60, green: 0.80, blue: 0.67, alpha: 1)
        case 2: return UIColor(red: 0.90, green: 0.55, blue: 0.55, alpha: 1)
        default: return UIColor(red: 0.82, green: 0.84, blue: 0.88, alpha: 1)
        }
    }

    private func tileTextColor(_ status: Int) -> UIColor {
        switch status {
        case 1: return UIColor(red: 0.08, green: 0.42, blue: 0.26, alpha: 1)
        case 2: return AppTheme.danger
        default: return AppTheme.secondaryText
        }
    }
}

private final class ServiceTileView: UIView {
    private let service: DiversionService
    private let action: (DiversionService) -> Void

    init(service: DiversionService, action: @escaping (DiversionService) -> Void) {
        self.service = service
        self.action = action
        super.init(frame: .zero)
        isUserInteractionEnabled = service.editable
        if service.editable {
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        action(service)
    }
}
