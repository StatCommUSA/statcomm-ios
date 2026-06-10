import AuthenticationServices
import Foundation
import UIKit

@MainActor
final class PasskeyCoordinator: NSObject {
    enum Flow {
        case registration(PasskeyOptionsResponse, name: String?)
        case authentication(PasskeyOptionsResponse)
    }

    private weak var presentationAnchorView: UIView?
    private var completion: ((Result<Any, Error>) -> Void)?

    init(presentationAnchorView: UIView) {
        self.presentationAnchorView = presentationAnchorView
        super.init()
    }

    func perform(_ flow: Flow) async throws -> Any {
        try await withCheckedThrowingContinuation { continuation in
            completion = { result in
                continuation.resume(with: result)
            }

            do {
                let request = try authorizationRequest(for: flow)
                let controller = ASAuthorizationController(authorizationRequests: [request])
                controller.delegate = self
                controller.presentationContextProvider = self
                controller.performRequests()
            } catch {
                completion = nil
                continuation.resume(throwing: error)
            }
        }
    }

    private func authorizationRequest(for flow: Flow) throws -> ASAuthorizationRequest {
        switch flow {
        case .registration(let options, _):
            guard let rpId = options.publicKey.rp?.id ?? options.publicKey.rpId,
                  let user = options.publicKey.user,
                  let challenge = Data(base64URLEncoded: options.publicKey.challenge),
                  let userId = Data(base64URLEncoded: user.id)
            else {
                throw StatCommAPIError.invalidResponse
            }

            let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpId)
            let request = provider.createCredentialRegistrationRequest(
                challenge: challenge,
                name: user.name,
                userID: userId
            )
            request.displayName = user.displayName
            return request

        case .authentication(let options):
            guard let rpId = options.publicKey.rpId ?? options.publicKey.rp?.id,
                  let challenge = Data(base64URLEncoded: options.publicKey.challenge)
            else {
                throw StatCommAPIError.invalidResponse
            }

            let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpId)
            return provider.createCredentialAssertionRequest(challenge: challenge)
        }
    }
}

extension PasskeyCoordinator: ASAuthorizationControllerDelegate {
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        Task { @MainActor in
            if let registration = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration {
                let response = PasskeyRegistrationResponse(
                    id: registration.credentialID.base64URLEncodedString(),
                    rawId: registration.credentialID.base64URLEncodedString(),
                    clientDataJSON: registration.rawClientDataJSON.base64URLEncodedString(),
                    attestationObject: registration.rawAttestationObject?.base64URLEncodedString() ?? "",
                    name: UIDevice.current.name
                )
                completion?(.success(response))
                completion = nil
                return
            }

            if let assertion = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion {
                let response = PasskeyAuthenticationResponse(
                    rawId: assertion.credentialID.base64URLEncodedString(),
                    clientDataJSON: assertion.rawClientDataJSON.base64URLEncodedString(),
                    authenticatorData: assertion.rawAuthenticatorData.base64URLEncodedString(),
                    signature: assertion.signature.base64URLEncodedString()
                )
                completion?(.success(response))
                completion = nil
                return
            }

            completion?(.failure(StatCommAPIError.invalidResponse))
            completion = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        Task { @MainActor in
            completion?(.failure(error))
            completion = nil
        }
    }
}

extension PasskeyCoordinator: ASAuthorizationControllerPresentationContextProviding {
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            presentationAnchorView?.window ?? ASPresentationAnchor()
        }
    }
}

extension Data {
    init?(base64URLEncoded value: String) {
        var base64 = value.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padding = (4 - base64.count % 4) % 4
        base64 += String(repeating: "=", count: padding)
        self.init(base64Encoded: base64)
    }

    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
