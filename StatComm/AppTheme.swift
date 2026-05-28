import UIKit

enum AppTheme {
    static let background = UIColor(red: 0.10, green: 0.13, blue: 0.17, alpha: 1)
    static let panel = UIColor(red: 0.15, green: 0.18, blue: 0.23, alpha: 1)
    static let fieldBackground = UIColor(red: 0.96, green: 0.98, blue: 1.00, alpha: 1)
    static let primary = UIColor(red: 0.00, green: 0.48, blue: 0.42, alpha: 1)
    static let danger = UIColor(red: 0.78, green: 0.15, blue: 0.18, alpha: 1)
    static let text = UIColor.white
    static let mutedText = UIColor(red: 0.73, green: 0.78, blue: 0.84, alpha: 1)

    static func applyBase(to view: UIView) {
        view.backgroundColor = background
    }

    static func styleTextField(_ textField: UITextField, placeholder: String? = nil) {
        textField.backgroundColor = fieldBackground
        textField.textColor = UIColor(red: 0.08, green: 0.10, blue: 0.13, alpha: 1)
        textField.tintColor = primary
        textField.layer.cornerRadius = 10
        textField.layer.masksToBounds = true
        textField.layer.borderWidth = 1
        textField.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        textField.clearButtonMode = .whileEditing
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no

        if let placeholder {
            textField.attributedPlaceholder = NSAttributedString(
                string: placeholder,
                attributes: [.foregroundColor: UIColor.systemGray]
            )
        }
    }

    static func stylePrimaryButton(_ button: UIButton, title: String? = nil) {
        button.configuration = nil
        if let title {
            button.setTitle(title, for: .normal)
        }
        button.backgroundColor = primary
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.layer.cornerRadius = 10
        button.layer.masksToBounds = true
    }

    static func styleSecondaryButton(_ button: UIButton, title: String? = nil) {
        button.configuration = nil
        if let title {
            button.setTitle(title, for: .normal)
        }
        button.backgroundColor = .clear
        button.setTitleColor(mutedText, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
    }

    static func styleStatusLabel(_ label: UILabel, connected: Bool) {
        label.backgroundColor = connected ? primary : danger
        label.textColor = .white
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
    }
}
