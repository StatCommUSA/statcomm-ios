import UIKit

enum AppTheme {
    static let background = UIColor(red: 0.141, green: 0.169, blue: 0.212, alpha: 1)
    static let logoBackground = UIColor(red: 0.141, green: 0.169, blue: 0.212, alpha: 1)
    static let panel = UIColor(red: 0.180, green: 0.205, blue: 0.250, alpha: 1)
    static let primary = UIColor(red: 0.000, green: 0.561, blue: 0.498, alpha: 1)
    static let primaryPressed = UIColor(red: 0.000, green: 0.443, blue: 0.396, alpha: 1)
    static let danger = UIColor(red: 0.78, green: 0.15, blue: 0.18, alpha: 1)
    static let warning = UIColor(red: 0.95, green: 0.70, blue: 0.16, alpha: 1)
    static let success = UIColor(red: 0.22, green: 0.62, blue: 0.38, alpha: 1)
    static let text = UIColor.white
    static let mutedText = UIColor(red: 0.78, green: 0.83, blue: 0.89, alpha: 1)
    static let fieldBackground = UIColor(red: 0.96, green: 0.98, blue: 1.00, alpha: 1)
    static let contentBackground = UIColor(red: 0.946, green: 0.955, blue: 0.969, alpha: 1)
    static let cardBackground = UIColor.white
    static let darkText = UIColor(red: 0.126, green: 0.165, blue: 0.208, alpha: 1)
    static let secondaryText = UIColor(red: 0.412, green: 0.459, blue: 0.525, alpha: 1)

    static func applyBase(to view: UIView) {
        view.backgroundColor = background
    }

    static func applyContentBase(to view: UIView) {
        view.backgroundColor = contentBackground
    }

    static func styleTextField(_ textField: UITextField, placeholder: String) {
        textField.backgroundColor = fieldBackground
        textField.textColor = UIColor(red: 0.08, green: 0.10, blue: 0.13, alpha: 1)
        textField.tintColor = primary
        textField.font = .systemFont(ofSize: 15, weight: .medium)
        textField.layer.cornerRadius = 8
        textField.layer.masksToBounds = true
        textField.clearButtonMode = .whileEditing
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor.systemGray]
        )
    }

    static func stylePrimaryButton(_ button: UIButton, title: String) {
        button.configuration = nil
        button.setTitle(title, for: .normal)
        button.setBackgroundImage(image(color: primary), for: .normal)
        button.setBackgroundImage(image(color: primaryPressed), for: .highlighted)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
        button.layer.cornerRadius = 8
        button.layer.masksToBounds = true
    }

    static func styleSecondaryButton(_ button: UIButton, title: String) {
        let normal = UIColor.white.withAlphaComponent(0.07)
        let highlighted = UIColor.white.withAlphaComponent(0.13)

        button.configuration = nil
        button.setTitle(title, for: .normal)
        button.setBackgroundImage(image(color: normal), for: .normal)
        button.setBackgroundImage(image(color: highlighted), for: .highlighted)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        button.layer.cornerRadius = 8
        button.layer.masksToBounds = true
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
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
