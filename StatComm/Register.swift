//
//  Register.swift
//  StatComm
//
//  Created by Chris Lee on 7/5/25.
//

import UIKit
import PhotosUI
import AuthenticationServices

class Register: UIViewController, PHPickerViewControllerDelegate, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {

    @IBOutlet weak var emailTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!
    @IBOutlet weak var confirmPasswordTextField: UITextField!
    @IBOutlet weak var avatarImageView: UIImageView!
    @IBOutlet weak var avatarButton: UIButton!

    @IBOutlet weak var messageLabel: UILabel?
    var selectedAvatarImage: UIImage?

    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyBase(to: view)
        styleScreen()
        
        // Set delegates
        emailTextField.delegate = self
        passwordTextField.delegate = self
        confirmPasswordTextField.delegate = self
        
        // Set return key behavior
        emailTextField.returnKeyType = .next
        passwordTextField.returnKeyType = .next
        confirmPasswordTextField.returnKeyType = .done

        // Dismiss keyboard when tapping outside
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)

        // Style avatar image
        avatarImageView.layer.cornerRadius = avatarImageView.frame.height / 2
        avatarImageView.clipsToBounds = true
        avatarImageView.contentMode = .scaleAspectFill

        // Text content types
        emailTextField.textContentType = .username
        passwordTextField.textContentType = .newPassword
        confirmPasswordTextField.textContentType = .newPassword

        // Secure entry and disable unwanted text features
        [passwordTextField, confirmPasswordTextField].forEach { field in
            field.isSecureTextEntry = true
            field.autocorrectionType = .no
            field.spellCheckingType = .no
            field.smartQuotesType = .no
        }

        // Password rules (iOS 12+)
        if #available(iOS 12.0, *) {
            passwordTextField.passwordRules = UITextInputPasswordRules(descriptor:
                "required: upper; required: lower; required: digit; minlength: 8;"
            )
        }
    }

    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // Attempt to show saved credentials or suggest strong password
        let request = ASAuthorizationPasswordProvider().createRequest()
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }
    
    @objc func dismissKeyboard() {
        view.endEditing(true)
    }

    // MARK: - Select Avatar Button Tapped

    @IBAction func avatarButtonTapped(_ sender: UIButton) {
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .images

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    // PHPicker Delegate
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }

        if provider.canLoadObject(ofClass: UIImage.self) {
            provider.loadObject(ofClass: UIImage.self) { [weak self] image, error in
                DispatchQueue.main.async {
                    if let uiImage = image as? UIImage {
                        self?.selectedAvatarImage = uiImage
                        self?.avatarImageView.image = uiImage
                    }
                }
            }
        }
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        if let credential = authorization.credential as? ASPasswordCredential {
            emailTextField.text = credential.user
            passwordTextField.text = credential.password
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        // You can log or ignore the error here
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        return self.view.window!
    }

    // MARK: - Register Button Tapped

    @IBAction func registerButtonTapped(_ sender: UIButton) {
        view.endEditing(true)
        // Validate inputs first
        guard let email = emailTextField.text, !email.isEmpty,
              let passwordA = passwordTextField.text, !passwordA.isEmpty,
              let passwordB = confirmPasswordTextField.text, !passwordB.isEmpty else {
            showAlert(message: "Please fill out all fields.")
            return
        }

        guard passwordA == passwordB else {
            showAlert(message: "Passwords do not match.")
            return
        }

        guard let avatarImage = selectedAvatarImage else {
            showAlert(message: "Please select an avatar image.")
            return
        }

        // Proceed with registration API call
        registerUser(email: email, password: passwordA, avatar: avatarImage)
    }

    @IBAction func backToLoginTapped(_ sender: UIButton) {
        self.dismiss(animated: true)
    }
    
    // Helper: Show alert
    func showAlert(message: String) {
        let alert = UIAlertController(title: "Registration", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    // MARK: - Registration API Call

    func registerUser(email: String, password: String, avatar: UIImage) {
        guard let url = URL(string: "https://app.statcomm.net/api/register") else {
            updateMessageLabel(text: "Invalid URL", success: false)
            return
        }

        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var data = Data()

        // Email
        data.append("--\(boundary)\r\n".data(using: .utf8)!)
        data.append("Content-Disposition: form-data; name=\"email\"\r\n\r\n".data(using: .utf8)!)
        data.append("\(email)\r\n".data(using: .utf8)!)

        // Password
        data.append("--\(boundary)\r\n".data(using: .utf8)!)
        data.append("Content-Disposition: form-data; name=\"password\"\r\n\r\n".data(using: .utf8)!)
        data.append("\(password)\r\n".data(using: .utf8)!)

        // Password confirmation
        data.append("--\(boundary)\r\n".data(using: .utf8)!)
        data.append("Content-Disposition: form-data; name=\"password_confirmation\"\r\n\r\n".data(using: .utf8)!)
        data.append("\(password)\r\n".data(using: .utf8)!)

        // Avatar
        if let imageData = avatar.jpegData(compressionQuality: 0.8) {
            data.append("--\(boundary)\r\n".data(using: .utf8)!)
            data.append("Content-Disposition: form-data; name=\"avatar\"; filename=\"avatar.jpg\"\r\n".data(using: .utf8)!)
            data.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
            data.append(imageData)
            data.append("\r\n".data(using: .utf8)!)
        }

        // End boundary
        data.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = data

        let task = URLSession.shared.dataTask(with: request) { responseData, response, error in
            if let error = error {
                self.updateMessageLabel(text: "Error: \(error.localizedDescription)", success: false)
                return
            }

            guard let data = responseData else {
                self.updateMessageLabel(text: "No response from server", success: false)
                return
            }

            do {
                if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let _ = json["message"] as? String {
                        // Registration successful — try login
                        Task {
                            do {
                                let _ = try await StatCommAPI.shared.login(email: email, password: password)
                                DispatchQueue.main.async {
                                    let storyboard = UIStoryboard(name: "Main", bundle: nil)
                                    if let webVC = storyboard.instantiateViewController(withIdentifier: "WebView") as? WebView {
                                        webVC.modalPresentationStyle = .fullScreen
                                        self.present(webVC, animated: true)
                                    }
                                }
                            } catch {
                                DispatchQueue.main.async {
                                    self.updateMessageLabel(text: "Registered but failed to log in: \(error.localizedDescription)", success: false)
                                }
                            }
                        }
                    } else if let errors = json["errors"] as? [String: Any],
                              let firstError = errors.values.first as? [String],
                              let firstMsg = firstError.first {
                        self.updateMessageLabel(text: firstMsg, success: false)
                    } else {
                        self.updateMessageLabel(text: "Unexpected server response", success: false)
                    }
                }
            } catch {
                self.updateMessageLabel(text: "Failed to parse server response", success: false)
            }
        }

        task.resume()
    }

    
    func updateMessageLabel(text: String, success: Bool) {
        DispatchQueue.main.async {
            self.messageLabel?.text = text
            self.messageLabel?.textColor = success ? UIColor.systemGreen : UIColor.systemRed
        }
    }

    private func styleScreen() {
        AppTheme.styleTextField(emailTextField, placeholder: "Email address")
        AppTheme.styleTextField(passwordTextField, placeholder: "Password")
        AppTheme.styleTextField(confirmPasswordTextField, placeholder: "Confirm password")

        avatarImageView.backgroundColor = AppTheme.panel
        avatarImageView.layer.borderWidth = 2
        avatarImageView.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor

        messageLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        messageLabel?.numberOfLines = 0

        for case let label as UILabel in view.subviews where label !== messageLabel {
            label.textColor = AppTheme.mutedText
            label.font = .systemFont(ofSize: 15, weight: .medium)
        }

        for case let button as UIButton in view.subviews {
            let title = button.configuration?.title ?? button.title(for: .normal)
            if title == "Register" {
                AppTheme.stylePrimaryButton(button, title: title)
            } else {
                AppTheme.styleSecondaryButton(button, title: title)
            }
        }
    }
}

extension Register: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField == emailTextField {
            passwordTextField.becomeFirstResponder()
        } else if textField == passwordTextField {
            confirmPasswordTextField.becomeFirstResponder()
        } else if textField == confirmPasswordTextField {
            textField.resignFirstResponder()
            avatarButtonTapped(avatarButton)
        }
        return true
    }
}
