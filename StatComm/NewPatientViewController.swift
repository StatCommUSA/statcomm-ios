import UIKit

private final class QuestionTextField: UITextField {
    let questionId: Int

    init(questionId: Int) {
        self.questionId = questionId
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class QuestionOptionButton: UIButton {
    let questionId: Int
    let optionId: Int
    var optionTitle = ""

    init(questionId: Int, optionId: Int) {
        self.questionId = questionId
        self.optionId = optionId
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

@MainActor
final class NewPatientViewController: UIViewController {
    var onPatientCreated: ((Int) -> Void)?

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private let messageLabel = UILabel()
    private let sendButton = UIButton(type: .system)
    private var options: PatientCreateOptionsResponse?
    private var selectedHospital: PatientCreateHospital?
    private var selectedTransportTeam: PatientCreateTransportTeam?
    private var selectedTransportUnit: PatientCreateUnit?
    private var selectedComplaint: PatientCreateComplaint?
    private var selectedSymptoms: [String] = []
    private var selectedInterventions: [String] = []
    private var selectedQuestionOptions: [Int: Int] = [:]
    private var selectedQuestionTextAnswers: [Int: String] = [:]
    private var selectedQuestionCheckboxAnswers: [Int: Set<Int>] = [:]
    private var questionControls: [Int: UIControl] = [:]
    private var questionStacks: [Int: UIView] = [:]
    private var originalScrollIndicatorInsets = UIEdgeInsets.zero

    private let transportTeamButton = UIButton(type: .system)
    private let transportUnitButton = UIButton(type: .system)
    private let hospitalButton = UIButton(type: .system)
    private let diversionLabel = UILabel()
    private let priorityControl = UISegmentedControl(items: ["1", "2", "3"])
    private let cardiacSwitch = UISwitch()
    private let strokeSwitch = UISwitch()
    private let traumaSwitch = UISwitch()
    private let ageField = UITextField()
    private let ageSelectorControl = UISegmentedControl(items: ["Y", "M", "D"])
    private let genderControl = UISegmentedControl(items: ["Male", "Female", "Other"])
    private let complaintButton = UIButton(type: .system)
    private let bpSysField = UITextField()
    private let bpDiaField = UITextField()
    private let hrField = UITextField()
    private let rrField = UITextField()
    private let spo2Field = UITextField()
    private let o2Button = UIButton(type: .system)
    private let gcsButton = UIButton(type: .system)
    private let airwayButton = UIButton(type: .system)
    private let circulationButton = UIButton(type: .system)
    private let symptomsButton = UIButton(type: .system)
    private let interventionsButton = UIButton(type: .system)
    private let narrativeView = UITextView()
    private let etaField = UITextField()

    private var o2Delivery = "Room Air"
    private var gcs = ""
    private var airwayStatus = ""
    private var circulatoryStatus = ""

    private var isPrehospital: Bool {
        options?.mode == "prehospital"
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "New Patient"
        AppTheme.applyContentBase(to: view)
        configureNavigation()
        configureViews()
        configureLayout()
        configureKeyboardDismissal()
        loadOptions()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureNavigation() {
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationController?.navigationBar.tintColor = AppTheme.primary
    }

    private func configureViews() {
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        stackView.axis = .vertical
        stackView.spacing = 10
        stackView.translatesAutoresizingMaskIntoConstraints = false

        messageLabel.textColor = AppTheme.secondaryText
        messageLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        [ageField, bpSysField, bpDiaField, hrField, rrField, spo2Field, etaField].forEach {
            AppTheme.styleTextField($0, placeholder: "")
            $0.keyboardType = .numberPad
            $0.heightAnchor.constraint(equalToConstant: 40).isActive = true
        }

        ageField.placeholder = "Age"
        bpSysField.placeholder = "Sys"
        bpDiaField.placeholder = "Dia"
        hrField.placeholder = "HR"
        rrField.placeholder = "RR"
        spo2Field.placeholder = "SpO2"
        etaField.placeholder = "ETA minutes"

        priorityControl.selectedSegmentIndex = 1
        ageSelectorControl.selectedSegmentIndex = 0
        genderControl.selectedSegmentIndex = 2

        configureMenuButton(transportTeamButton, title: "Select transporting team")
        configureMenuButton(transportUnitButton, title: "Select transport unit")
        configureMenuButton(hospitalButton, title: "Select receiving facility")
        configureMenuButton(complaintButton, title: "Select complaint")
        configureMenuButton(o2Button, title: "Room Air")
        configureMenuButton(gcsButton, title: "Select GCS")
        configureMenuButton(airwayButton, title: "Select airway status")
        configureMenuButton(circulationButton, title: "Select circulatory status")
        configureMenuButton(symptomsButton, title: "Search symptoms")
        configureMenuButton(interventionsButton, title: "Search interventions")

        o2Button.menu = makeStringMenu(["Room Air", "NC", "NRB", "Vent", "NIPPV"]) { [weak self] value in
            self?.o2Delivery = value
            self?.o2Button.setTitle(value, for: .normal)
        }
        o2Button.showsMenuAsPrimaryAction = true

        gcsButton.menu = makeStringMenu((3...15).reversed().map { "GCS is \($0)" }) { [weak self] value in
            self?.gcs = value
            self?.gcsButton.setTitle(value.replacingOccurrences(of: "GCS is ", with: ""), for: .normal)
        }
        gcsButton.showsMenuAsPrimaryAction = true

        let airwayOptions = [
            ("Airway is patent with spontaneous breathing", "Patent - Spontaneous Breathing"),
            ("Airway is patent with assisted breathing", "Patent - Assisted Breathing"),
            ("Advanced airway is in place", "Advanced Airway"),
            ("Cannot secure adequate airway", "Cannot Secure")
        ]
        airwayButton.menu = UIMenu(children: airwayOptions.map { value, title in
            UIAction(title: title) { [weak self] _ in
                self?.dismissKeyboard()
                self?.airwayStatus = value
                self?.airwayButton.setTitle(title, for: .normal)
            }
        })
        airwayButton.showsMenuAsPrimaryAction = true

        let circulationOptions = [
            ("Strong pulses, regular rhythm/rate, skin color normal", "Normal"),
            ("Signs of poor perfusion present", "Poor Perfusion"),
            ("Active hemorrhage", "Active Hemorrhage"),
            ("No pulse, CPR in progress", "No Pulse / CPR")
        ]
        circulationButton.menu = UIMenu(children: circulationOptions.map { value, title in
            UIAction(title: title) { [weak self] _ in
                self?.dismissKeyboard()
                self?.circulatoryStatus = value
                self?.circulationButton.setTitle(title, for: .normal)
            }
        })
        circulationButton.showsMenuAsPrimaryAction = true

        symptomsButton.addTarget(self, action: #selector(selectSymptoms), for: .touchUpInside)
        interventionsButton.addTarget(self, action: #selector(selectInterventions), for: .touchUpInside)

        narrativeView.backgroundColor = AppTheme.fieldBackground
        narrativeView.textColor = AppTheme.darkText
        narrativeView.font = .systemFont(ofSize: 15, weight: .regular)
        narrativeView.layer.cornerRadius = 8
        narrativeView.heightAnchor.constraint(equalToConstant: 94).isActive = true

        AppTheme.stylePrimaryButton(sendButton, title: "Send")
        sendButton.addTarget(self, action: #selector(sendTapped), for: .touchUpInside)
        sendButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
    }

    private func configureKeyboardDismissal() {
        originalScrollIndicatorInsets = scrollView.scrollIndicatorInsets

        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        [
            transportTeamButton,
            transportUnitButton,
            hospitalButton,
            complaintButton,
            o2Button,
            gcsButton,
            airwayButton,
            circulationButton,
            symptomsButton,
            interventionsButton,
            sendButton
        ].forEach { $0.addTarget(self, action: #selector(dismissKeyboard), for: .touchDown) }

        [
            priorityControl,
            ageSelectorControl,
            genderControl,
            cardiacSwitch,
            strokeSwitch,
            traumaSwitch
        ].forEach { $0.addTarget(self, action: #selector(dismissKeyboard), for: .valueChanged) }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillChangeFrame),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillHide),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    private func configureLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -24)
        ])

        stackView.addArrangedSubview(messageLabel)
    }

    private func loadOptions() {
        messageLabel.text = "Loading form..."
        sendButton.isEnabled = false
        Task { [weak self] in
            do {
                let options = try await StatCommAPI.shared.fetchPatientCreateOptions()
                await MainActor.run {
                    self?.options = options
                    self?.renderForm()
                }
            } catch {
                await MainActor.run {
                    self?.messageLabel.text = "Unable to load the new patient form."
                }
            }
        }
    }

    private func renderForm() {
        stackView.arrangedSubviews.forEach {
            stackView.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        if isPrehospital {
            stackView.addArrangedSubview(section(title: "Destination", views: [hospitalButton, diversionLabel]))
        } else {
            stackView.addArrangedSubview(section(title: "Transport", views: [transportTeamButton, transportUnitButton, etaField]))
        }

        stackView.addArrangedSubview(section(title: "Priority & Alerts", views: [
            labeled("Priority", priorityControl),
            alertRow(title: "Cardiac", control: cardiacSwitch),
            alertRow(title: "Stroke", control: strokeSwitch),
            alertRow(title: "Trauma", control: traumaSwitch)
        ]))

        stackView.addArrangedSubview(section(title: "Patient Details", views: [
            horizontal([ageField, ageSelectorControl]),
            labeled("Gender", genderControl),
            complaintButton
        ]))

        stackView.addArrangedSubview(section(title: "Vitals", views: [
            horizontal([bpSysField, bpDiaField]),
            horizontal([hrField, rrField, spo2Field]),
            o2Button
        ]))

        if isPrehospital {
            stackView.addArrangedSubview(section(title: "Assessment", views: [gcsButton, airwayButton, circulationButton]))
            stackView.addArrangedSubview(section(title: "Symptoms & Interventions", views: [symptomsButton, interventionsButton]))
        } else {
            stackView.addArrangedSubview(section(title: "Interventions", views: [interventionsButton]))
            stackView.addArrangedSubview(section(title: "Patient Information", views: [narrativeView]))
        }

        stackView.addArrangedSubview(sendButton)
        sendButton.isEnabled = true
        refreshMenus()
    }

    private func refreshMenus() {
        guard let options else { return }

        hospitalButton.menu = UIMenu(children: options.teams.hospitals.map { hospital in
            UIAction(title: hospital.name) { [weak self] _ in
                self?.dismissKeyboard()
                self?.selectedHospital = hospital
                self?.hospitalButton.setTitle(hospital.name, for: .normal)
                self?.diversionLabel.text = hospital.diversionSummary
                self?.diversionLabel.textColor = hospital.diversionIsRed ? AppTheme.danger : AppTheme.success
            }
        })
        hospitalButton.showsMenuAsPrimaryAction = true

        transportTeamButton.menu = UIMenu(children: options.teams.prehospital.map { team in
            UIAction(title: team.name) { [weak self] _ in
                self?.dismissKeyboard()
                self?.selectedTransportTeam = team
                self?.selectedTransportUnit = nil
                self?.transportTeamButton.setTitle(team.name, for: .normal)
                self?.transportUnitButton.setTitle("Select transport unit", for: .normal)
                self?.refreshTransportUnits()
            }
        })
        transportTeamButton.showsMenuAsPrimaryAction = true

        complaintButton.menu = UIMenu(children: options.complaints.map { complaint in
            UIAction(title: complaint.name) { [weak self] _ in
                self?.dismissKeyboard()
                self?.selectedComplaint = complaint
                self?.selectedQuestionOptions.removeAll()
                self?.selectedQuestionTextAnswers.removeAll()
                self?.selectedQuestionCheckboxAnswers.removeAll()
                self?.complaintButton.setTitle(complaint.name, for: .normal)
                self?.renderQuestionsIfNeeded(for: complaint)
            }
        })
        complaintButton.showsMenuAsPrimaryAction = true
    }

    private func refreshTransportUnits() {
        let units = selectedTransportTeam?.units ?? []
        transportUnitButton.menu = UIMenu(children: units.map { unit in
            UIAction(title: unit.name) { [weak self] _ in
                self?.dismissKeyboard()
                self?.selectedTransportUnit = unit
                self?.transportUnitButton.setTitle(unit.name, for: .normal)
            }
        })
        transportUnitButton.showsMenuAsPrimaryAction = true
    }

    private func renderQuestionsIfNeeded(for complaint: PatientCreateComplaint) {
        questionStacks.values.forEach { view in
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        questionStacks.removeAll()
        questionControls.removeAll()

        guard isPrehospital else { return }

        let visibleQuestions = visibleQuestions(for: complaint)
        guard !visibleQuestions.isEmpty else { return }

        let views = visibleQuestions.map { makeQuestionView($0, complaint: complaint) }
        let questionsSection = section(title: "Complaint Questions", views: views)
        questionStacks[-1] = questionsSection
        stackView.insertArrangedSubview(questionsSection, at: min(4, stackView.arrangedSubviews.count))
    }

    private func visibleQuestions(for complaint: PatientCreateComplaint) -> [PatientCreateQuestion] {
        var visible = complaint.questions.filter { $0.parentOptionId == nil }
        var seen = Set(visible.map(\.id))
        var selectedOptionIds = Set(selectedQuestionOptions.values)

        while !selectedOptionIds.isEmpty {
            let children = complaint.questions.filter { question in
                guard let parentOptionId = question.parentOptionId else { return false }
                return selectedOptionIds.contains(parentOptionId) && !seen.contains(question.id)
            }

            if children.isEmpty {
                break
            }

            children.forEach { question in
                visible.append(question)
                seen.insert(question.id)
            }
            selectedOptionIds = Set(children.compactMap { selectedQuestionOptions[$0.id] })
        }

        return visible
    }

    private func makeQuestionView(_ question: PatientCreateQuestion, complaint: PatientCreateComplaint) -> UIView {
        let title = UILabel()
        title.text = question.text
        title.textColor = AppTheme.darkText
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.numberOfLines = 0

        let answerView: UIView
        switch question.inputType.lowercased() {
        case "text":
            let field = QuestionTextField(questionId: question.id)
            AppTheme.styleTextField(field, placeholder: "Type answer")
            field.returnKeyType = .done
            field.text = selectedQuestionTextAnswers[question.id]
            field.heightAnchor.constraint(equalToConstant: 40).isActive = true
            field.addTarget(self, action: #selector(questionTextChanged(_:)), for: .editingChanged)
            field.addTarget(self, action: #selector(questionTextDidEnd(_:)), for: .editingDidEndOnExit)
            questionControls[question.id] = field
            answerView = field

        case "checkbox":
            let selected = selectedQuestionCheckboxAnswers[question.id] ?? []
            let optionStack = UIStackView(arrangedSubviews: question.options.map { option in
                let button = QuestionOptionButton(questionId: question.id, optionId: option.id)
                styleCheckboxButton(button, title: option.text, isSelected: selected.contains(option.id))
                button.addTarget(self, action: #selector(questionCheckboxTapped(_:)), for: .touchUpInside)
                return button
            })
            optionStack.axis = .vertical
            optionStack.spacing = 6
            answerView = optionStack

        default:
            let button = UIButton(type: .system)
            let selectedOption = question.options.first { $0.id == selectedQuestionOptions[question.id] }
            configureMenuButton(button, title: selectedOption?.text ?? "Select")
            button.menu = UIMenu(children: question.options.map { option in
                UIAction(title: option.text) { [weak self] _ in
                    self?.dismissKeyboard()
                    self?.selectedQuestionOptions[question.id] = option.id
                    button.setTitle(option.text, for: .normal)
                    button.tag = option.id
                    self?.renderQuestionsIfNeeded(for: complaint)
                }
            })
            button.showsMenuAsPrimaryAction = true
            button.tag = selectedOption?.id ?? 0
            questionControls[question.id] = button
            answerView = button
        }

        let stack = UIStackView(arrangedSubviews: [title, answerView])
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }

    @objc private func questionTextChanged(_ sender: QuestionTextField) {
        selectedQuestionTextAnswers[sender.questionId] = sender.text ?? ""
    }

    @objc private func questionTextDidEnd(_ sender: QuestionTextField) {
        selectedQuestionTextAnswers[sender.questionId] = sender.text ?? ""
        sender.resignFirstResponder()
    }

    @objc private func questionCheckboxTapped(_ sender: QuestionOptionButton) {
        dismissKeyboard()
        var selected = selectedQuestionCheckboxAnswers[sender.questionId] ?? []
        if selected.contains(sender.optionId) {
            selected.remove(sender.optionId)
        } else {
            selected.insert(sender.optionId)
        }
        selectedQuestionCheckboxAnswers[sender.questionId] = selected
        styleCheckboxButton(sender, title: sender.optionTitle, isSelected: selected.contains(sender.optionId))
    }

    @objc private func selectSymptoms() {
        dismissKeyboard()
        guard let options else { return }
        presentMultiSelect(title: "Associated Symptoms", values: options.associatedSymptoms, selected: selectedSymptoms) { [weak self] values in
            self?.selectedSymptoms = values
            self?.symptomsButton.setTitle(values.isEmpty ? "Search symptoms" : "\(values.count) selected", for: .normal)
        }
    }

    @objc private func selectInterventions() {
        dismissKeyboard()
        guard let options else { return }
        presentMultiSelect(title: "Interventions", values: options.interventions, selected: selectedInterventions) { [weak self] values in
            self?.selectedInterventions = values
            self?.interventionsButton.setTitle(values.isEmpty ? "Search interventions" : "\(values.count) selected", for: .normal)
        }
    }

    private func presentMultiSelect(title: String, values: [String], selected: [String], completion: @escaping ([String]) -> Void) {
        let picker = SearchMultiSelectViewController(title: title, values: values, selected: selected, completion: completion)
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    @objc private func sendTapped() {
        dismissKeyboard()
        guard let request = buildRequest() else { return }
        sendButton.isEnabled = false
        sendButton.setTitle("Sending...", for: .normal)

        Task { [weak self] in
            do {
                let response = try await StatCommAPI.shared.createPatient(request)
                await MainActor.run {
                    self?.dismiss(animated: true) {
                        self?.onPatientCreated?(response.patient.id)
                    }
                }
            } catch {
                await MainActor.run {
                    self?.sendButton.isEnabled = true
                    self?.sendButton.setTitle("Send", for: .normal)
                    self?.showAlert(Self.message(for: error))
                }
            }
        }
    }

    private func buildRequest() -> NewPatientRequest? {
        guard
            let age = Int(ageField.text ?? ""),
            let priority = Int(priorityControl.titleForSegment(at: priorityControl.selectedSegmentIndex) ?? ""),
            let complaintId = selectedComplaint?.id,
            let hr = Int(hrField.text ?? ""),
            let rr = Int(rrField.text ?? ""),
            let bpSys = Int(bpSysField.text ?? ""),
            let bpDia = Int(bpDiaField.text ?? ""),
            let spo2 = Int(spo2Field.text ?? "")
        else {
            showAlert("Please complete the required fields.")
            return nil
        }

        if isPrehospital && (selectedHospital == nil || gcs.isEmpty || airwayStatus.isEmpty || circulatoryStatus.isEmpty) {
            showAlert("Please complete the destination and assessment fields.")
            return nil
        }

        var answers: [String: PatientAnswerValue] = [:]
        if isPrehospital {
            selectedQuestionOptions.forEach { questionId, optionId in
                answers[String(questionId)] = .string(String(optionId))
            }

            selectedQuestionTextAnswers.forEach { questionId, value in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    answers[String(questionId)] = .string(trimmed)
                }
            }

            selectedQuestionCheckboxAnswers.forEach { questionId, optionIds in
                let values = optionIds.sorted().map(String.init)
                if !values.isEmpty {
                    answers[String(questionId)] = .strings(values)
                }
            }
        }

        return NewPatientRequest(
            receiveTeamId: isPrehospital ? selectedHospital?.id : nil,
            transportTeamId: isPrehospital ? nil : selectedTransportTeam?.id,
            transportUnitId: isPrehospital ? nil : selectedTransportUnit?.id,
            priority: priority,
            alerts: NewPatientAlerts(trauma: traumaSwitch.isOn, stroke: strokeSwitch.isOn, cardiac: cardiacSwitch.isOn),
            age: age,
            ageSelector: ageSelectorControl.titleForSegment(at: ageSelectorControl.selectedSegmentIndex) ?? "Y",
            gender: genderControl.titleForSegment(at: genderControl.selectedSegmentIndex) ?? "Other",
            complaintId: complaintId,
            vitals: NewVitals(hr: hr, rr: rr, bpSys: bpSys, bpDia: bpDia, spo2: spo2, o2Delivery: o2Delivery),
            narrative: narrativeView.text ?? "",
            eta: etaField.text,
            gcs: isPrehospital ? gcs : nil,
            airwayStatus: isPrehospital ? airwayStatus : nil,
            circulatoryStatus: isPrehospital ? circulatoryStatus : nil,
            associatedSymptoms: isPrehospital ? selectedSymptoms : [],
            interventions: selectedInterventions,
            answers: answers
        )
    }

    private func configureMenuButton(_ button: UIButton, title: String) {
        button.configuration = nil
        button.setTitle(title, for: .normal)
        button.setTitleColor(AppTheme.darkText, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        button.contentHorizontalAlignment = .left
        button.backgroundColor = AppTheme.fieldBackground
        button.layer.cornerRadius = 8
        button.addTarget(self, action: #selector(dismissKeyboard), for: .touchDown)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
    }

    private func styleCheckboxButton(_ button: QuestionOptionButton, title: String, isSelected: Bool) {
        button.optionTitle = title
        let imageName = isSelected ? "checkmark.square.fill" : "square"
        var attributedTitle = AttributedString(title)
        attributedTitle.font = .systemFont(ofSize: 14, weight: .medium)
        attributedTitle.foregroundColor = AppTheme.darkText

        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: imageName)
        configuration.imagePadding = 8
        configuration.attributedTitle = attributedTitle
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 10)
        button.configuration = configuration
        button.tintColor = isSelected ? AppTheme.primary : AppTheme.secondaryText
        button.titleLabel?.numberOfLines = 0
        button.contentHorizontalAlignment = .left
        button.backgroundColor = AppTheme.fieldBackground
        button.layer.cornerRadius = 8
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
    }

    private func section(title: String, views: [UIView]) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = title.uppercased()
        titleLabel.textColor = AppTheme.secondaryText
        titleLabel.font = .systemFont(ofSize: 11, weight: .heavy)

        let stack = UIStackView(arrangedSubviews: [titleLabel] + views)
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.backgroundColor = AppTheme.cardBackground
        container.layer.cornerRadius = 8
        container.layer.borderWidth = 1
        container.layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12)
        ])

        return container
    }

    private func horizontal(_ views: [UIView]) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .horizontal
        stack.spacing = 8
        stack.distribution = .fillEqually
        return stack
    }

    private func labeled(_ title: String, _ view: UIView) -> UIView {
        let label = UILabel()
        label.text = title
        label.textColor = AppTheme.darkText
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        let stack = UIStackView(arrangedSubviews: [label, view])
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }

    private func alertRow(title: String, control: UISwitch) -> UIView {
        let label = UILabel()
        label.text = title
        label.textColor = AppTheme.darkText
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        let stack = UIStackView(arrangedSubviews: [label, control])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .equalSpacing
        return stack
    }

    private func makeStringMenu(_ values: [String], handler: @escaping (String) -> Void) -> UIMenu {
        UIMenu(children: values.map { value in
            UIAction(title: value) { [weak self] _ in
                self?.dismissKeyboard()
                handler(value)
            }
        })
    }

    private func showAlert(_ message: String) {
        let alert = UIAlertController(title: "New Patient", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private static func message(for error: Error) -> String {
        guard case StatCommAPIError.httpError(_, let body) = error else {
            return "Unable to create patient. Please try again."
        }

        if let data = body.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = json["error"] as? String {
                return error
            }

            if let message = json["message"] as? String {
                return message
            }

            if let errors = json["errors"] as? [String: Any],
               let first = errors.values.first as? [String],
               let message = first.first {
                return message
            }
        }

        return "Unable to create patient. Please check the required fields and try again."
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func keyboardWillChangeFrame(_ notification: Notification) {
        guard
            let userInfo = notification.userInfo,
            let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval,
            let keyboardFrame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }

        let convertedFrame = view.convert(keyboardFrame, from: nil)
        let overlap = max(0, view.bounds.maxY - convertedFrame.minY - view.safeAreaInsets.bottom)
        var insets = scrollView.contentInset
        insets.bottom = overlap + 24

        UIView.animate(withDuration: duration) {
            self.scrollView.contentInset = insets
            self.scrollView.scrollIndicatorInsets = insets
        }
    }

    @objc private func keyboardWillHide(_ notification: Notification) {
        let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval ?? 0.25

        UIView.animate(withDuration: duration) {
            self.scrollView.contentInset = .zero
            self.scrollView.scrollIndicatorInsets = self.originalScrollIndicatorInsets
        }
    }
}

@MainActor
final class SearchMultiSelectViewController: UIViewController {
    private let values: [String]
    private var filtered: [String]
    private var selected: Set<String>
    private let completion: ([String]) -> Void
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let searchController = UISearchController(searchResultsController: nil)

    init(title: String, values: [String], selected: [String], completion: @escaping ([String]) -> Void) {
        self.values = values
        self.filtered = values
        self.selected = Set(selected)
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyContentBase(to: view)
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(cancelTapped))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(doneTapped))
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        searchController.searchResultsUpdater = self
        searchController.searchBar.delegate = self
        searchController.searchBar.placeholder = "Search"
        searchController.searchBar.returnKeyType = .go

        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.dataSource = self
        tableView.delegate = self
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        searchController.isActive = true
        DispatchQueue.main.async { [weak self] in
            self?.searchController.searchBar.becomeFirstResponder()
        }
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func doneTapped() {
        let values = Array(selected).sorted()
        DispatchQueue.main.async { [weak self] in
            self?.completion(values)
            self?.dismiss(animated: true)
        }
    }
}

extension SearchMultiSelectViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        let term = searchController.searchBar.text?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        filtered = term.isEmpty ? values : values.filter { $0.lowercased().contains(term) }
        tableView.reloadData()
    }
}

extension SearchMultiSelectViewController: UISearchBarDelegate {
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        if let value = filtered.first {
            selected.insert(value)
            searchBar.text = ""
            filtered = values
            tableView.reloadData()
            DispatchQueue.main.async { [weak self] in
                self?.searchController.searchBar.becomeFirstResponder()
            }
            return
        }
    }
}

extension SearchMultiSelectViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        filtered.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let value = filtered[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.textLabel?.text = value
        cell.textLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        cell.accessoryType = selected.contains(value) ? .checkmark : .none
        cell.tintColor = AppTheme.primary
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let value = filtered[indexPath.row]
        if selected.contains(value) {
            selected.remove(value)
        } else {
            selected.insert(value)
        }
        searchController.searchBar.text = ""
        filtered = values
        tableView.reloadData()
        DispatchQueue.main.async { [weak self] in
            self?.searchController.searchBar.becomeFirstResponder()
        }
    }
}
