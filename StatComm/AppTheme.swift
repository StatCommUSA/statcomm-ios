import UIKit

enum AppTheme {
    static let background = UIColor(red: 0.147, green: 0.170, blue: 0.209, alpha: 1)
    static let panel = UIColor(red: 0.190, green: 0.218, blue: 0.265, alpha: 1)
    static let fieldBackground = UIColor(red: 0.96, green: 0.98, blue: 1.00, alpha: 1)
    static let primary = UIColor(red: 0.000, green: 0.561, blue: 0.498, alpha: 1)
    static let primaryPressed = UIColor(red: 0.000, green: 0.443, blue: 0.396, alpha: 1)
    static let danger = UIColor(red: 0.78, green: 0.15, blue: 0.18, alpha: 1)
    static let text = UIColor.white
    static let mutedText = UIColor(red: 0.78, green: 0.83, blue: 0.89, alpha: 1)

    static func applyBase(to view: UIView) {
        view.backgroundColor = background
    }

    static func styleTextField(_ textField: UITextField, placeholder: String? = nil) {
        textField.backgroundColor = fieldBackground
        textField.textColor = UIColor(red: 0.08, green: 0.10, blue: 0.13, alpha: 1)
        textField.tintColor = primary
        textField.layer.cornerRadius = 9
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
        button.setBackgroundImage(image(color: primary), for: .normal)
        button.setBackgroundImage(image(color: primaryPressed), for: .highlighted)
        button.setBackgroundImage(image(color: UIColor.systemGray3), for: .disabled)
        button.setTitleColor(.white, for: .normal)
        button.setTitleColor(UIColor.white.withAlphaComponent(0.70), for: .disabled)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        button.layer.cornerRadius = 9
        button.layer.masksToBounds = true
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
        button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 22, bottom: 8, right: 22)
    }

    static func styleSecondaryButton(_ button: UIButton, title: String? = nil) {
        button.configuration = nil
        if let title {
            button.setTitle(title, for: .normal)
        }
        let normal = UIColor.white.withAlphaComponent(0.07)
        let highlighted = UIColor.white.withAlphaComponent(0.13)
        button.backgroundColor = normal
        button.setBackgroundImage(image(color: normal), for: .normal)
        button.setBackgroundImage(image(color: highlighted), for: .highlighted)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        button.layer.cornerRadius = 9
        button.layer.masksToBounds = true
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        button.contentEdgeInsets = UIEdgeInsets(top: 8, left: 18, bottom: 8, right: 18)
    }

    static func styleStatusLabel(_ label: UILabel, connected: Bool) {
        label.backgroundColor = connected ? primary : danger
        label.textColor = .white
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
    }

    private static func image(color: UIColor) -> UIImage {
        let rect = CGRect(x: 0, y: 0, width: 1, height: 1)
        UIGraphicsBeginImageContextWithOptions(rect.size, false, 0)
        color.setFill()
        UIRectFill(rect)
        let image = UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
        UIGraphicsEndImageContext()
        return image
    }
}
