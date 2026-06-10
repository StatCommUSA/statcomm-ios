import Foundation
import UIKit

enum AppDiagnosticLevel: String, Encodable {
    case warning
    case error
}

final class AppDiagnostics {
    static let shared = AppDiagnostics()

    private let endpoint = URL(string: "https://app.statcomm.net/api/native/diagnostics")!
    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        session = URLSession(configuration: configuration)
    }

    static func warning(_ message: String, context: [String: String] = [:]) {
        shared.send(level: .warning, message: message, error: nil, context: context)
    }

    static func error(_ message: String, error: Error? = nil, context: [String: String] = [:]) {
        shared.send(level: .error, message: message, error: error, context: context)
    }

    private func send(level: AppDiagnosticLevel, message: String, error: Error?, context: [String: String]) {
        guard SecureStore.loginToken != nil else { return }

        var mergedContext = context
        if let error {
            mergedContext["error"] = describe(error)
            mergedContext["error_type"] = String(describing: type(of: error))
            if case let StatCommAPIError.httpError(status, _) = error {
                mergedContext["http_status"] = String(status)
            }
        }

        mergedContext["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        mergedContext["build"] = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "unknown"
        mergedContext["device"] = UIDevice.current.model
        mergedContext["system"] = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"

        Task.detached(priority: .utility) { [endpoint, session] in
            guard let token = SecureStore.loginToken else { return }

            let payload = DiagnosticPayload(
                level: level,
                message: String(message.prefix(500)),
                context: mergedContext.mapValues { String($0.prefix(500)) }
            )

            do {
                var request = URLRequest(url: endpoint)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.httpBody = try JSONEncoder().encode(payload)
                _ = try await session.data(for: request)
            } catch {
                return
            }
        }
    }

    private func describe(_ error: Error) -> String {
        if case let StatCommAPIError.httpError(_, message) = error {
            return message
        }

        if let decodingError = error as? DecodingError {
            switch decodingError {
            case .keyNotFound(let key, let context):
                return "Missing key \(key.stringValue): \(context.debugDescription)"
            case .typeMismatch(let type, let context):
                return "Type mismatch \(type): \(context.debugDescription)"
            case .valueNotFound(let type, let context):
                return "Value not found \(type): \(context.debugDescription)"
            case .dataCorrupted(let context):
                return "Data corrupted: \(context.debugDescription)"
            @unknown default:
                return String(describing: decodingError)
            }
        }

        if let urlError = error as? URLError {
            return urlError.localizedDescription
        }

        return String(describing: error)
    }
}

private struct DiagnosticPayload: Encodable {
    let level: AppDiagnosticLevel
    let message: String
    let context: [String: String]
}
