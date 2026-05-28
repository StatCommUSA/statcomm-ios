//
//  ViewController.swift
//  StatComm
//
//  Created by Chris Lee on 7/4/25.
//

import UIKit

class LoginScreen: UIViewController {
    
    @IBOutlet weak var emailAddressField: UITextField!
    @IBOutlet weak var passwordField: UITextField!
    @IBOutlet weak var errorLabel: UILabel!
    override func viewDidLoad() {
        super.viewDidLoad()
        AppTheme.applyBase(to: view)
        styleScreen()
        
        //MAKE KEYBOARD DISAPPEAR WITH SCREEN TAP
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false // allows taps on buttons still
        view.addGestureRecognizer(tap)
        
        emailAddressField.textContentType = .username
        emailAddressField.keyboardType = .emailAddress
        passwordField.textContentType = .password
    }
    
    
    @IBAction func loginButtonPress(_ sender: Any) {
        // Clear previous error message
        errorLabel.text = ""
        errorLabel.isHidden = true
        
        guard let email = emailAddressField.text, !email.isEmpty,
              let password = passwordField.text, !password.isEmpty else {
            errorLabel.text = "Please enter both email and password."
            errorLabel.isHidden = false
            return
        }
        
        Task {
            do {
                let _ = try await StatCommAPI.shared.login(email: email, password: password)
                
                await MainActor.run {
                    errorLabel.text = ""
                    errorLabel.isHidden = true
                    self.performSegue(withIdentifier: "loginSuccess", sender: self)
                }
            } catch let error as StatCommAPIError {
                await MainActor.run {
                    switch error {
                    case .invalidURL:
                        errorLabel.text = "Invalid login URL. Please try again later."
                    case .invalidResponse(let message):
                        errorLabel.text = "Invalid response: \(message)"
                    case .httpError(let status, let message):
                        errorLabel.text = (status == 401) ? "Invalid credentials. Please try again." : "Server error \(status): \(message)"
                    case .missingToken:
                        errorLabel.text = "Missing login token. Please try again."
                    @unknown default:
                        errorLabel.text = "An unknown error occurred. Please try again."
                    }
                    errorLabel.isHidden = false
                }
            } catch {
                await MainActor.run {
                    errorLabel.text = "An unknown error occurred. Please try again."
                    errorLabel.isHidden = false
                }
            }
        }
    }
    
    @objc func dismissKeyboard() {
        view.endEditing(true)
    }

    private func styleScreen() {
        AppTheme.styleTextField(emailAddressField, placeholder: "Email address")
        AppTheme.styleTextField(passwordField, placeholder: "Password")

        errorLabel.textColor = .systemRed
        errorLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        errorLabel.numberOfLines = 0

        for case let label as UILabel in view.subviews where label !== errorLabel {
            label.textColor = AppTheme.mutedText
            label.font = .systemFont(ofSize: 15, weight: .medium)
        }

        for case let button as UIButton in view.subviews {
            let title = button.configuration?.title ?? button.title(for: .normal)
            if title == "LOGIN" {
                AppTheme.stylePrimaryButton(button, title: title)
            } else {
                AppTheme.styleSecondaryButton(button, title: title)
            }
        }
    }
}
