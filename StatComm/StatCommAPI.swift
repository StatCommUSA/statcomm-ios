import Foundation

enum StatCommAPIError: Error {
    case invalidURL
    case invalidResponse
    case httpError(Int, String)
    case missingToken
}

struct User: Decodable {
    let id: Int
    let email: String
    let role: String
    let firstName: String?
    let lastName: String?
    let avatarUrl: String?
    let addressA: String?
    let addressB: String?
    let city: String?
    let state: String?
    let county: String?
    let zip: String?
    let cellphone: String?
    let attachedUnitId: Int?
    let defaultRadioChannel: Int?
    let traumaNotifications: UserSettingFlag?
    let cardiacNotifications: UserSettingFlag?
    let strokeNotifications: UserSettingFlag?
    let inboundEMSNotifications: UserSettingFlag?
    let firstLogin: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case role
        case firstName = "first_name"
        case lastName = "last_name"
        case avatarUrl = "avatar_url"
        case addressA = "address_a"
        case addressB = "address_b"
        case city
        case state
        case county
        case zip
        case cellphone
        case attachedUnitId = "attached_unit"
        case defaultRadioChannel = "default_radio_channel"
        case traumaNotifications = "trauma_notifications"
        case cardiacNotifications = "cardiac_notifications"
        case strokeNotifications = "stroke_notifications"
        case inboundEMSNotifications = "inbound_ems_notifications"
        case firstLogin = "first_login"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decodeFirstInt(forKey: .id) ?? 0
        email = try container.decodeFirstString(for: [.email]) ?? ""
        role = try container.decodeFirstString(for: [.role]) ?? ""
        firstName = try container.decodeFirstString(for: [.firstName])
        lastName = try container.decodeFirstString(for: [.lastName])
        avatarUrl = try container.decodeFirstString(for: [.avatarUrl])
        addressA = try container.decodeFirstString(for: [.addressA])
        addressB = try container.decodeFirstString(for: [.addressB])
        city = try container.decodeFirstString(for: [.city])
        state = try container.decodeFirstString(for: [.state])
        county = try container.decodeFirstString(for: [.county])
        zip = try container.decodeFirstString(for: [.zip])
        cellphone = try container.decodeFirstString(for: [.cellphone])
        attachedUnitId = try container.decodeFirstInt(forKey: .attachedUnitId)
        defaultRadioChannel = try container.decodeFirstInt(forKey: .defaultRadioChannel)
        traumaNotifications = (try? container.decodeIfPresent(UserSettingFlag.self, forKey: .traumaNotifications)) ?? nil
        cardiacNotifications = (try? container.decodeIfPresent(UserSettingFlag.self, forKey: .cardiacNotifications)) ?? nil
        strokeNotifications = (try? container.decodeIfPresent(UserSettingFlag.self, forKey: .strokeNotifications)) ?? nil
        inboundEMSNotifications = (try? container.decodeIfPresent(UserSettingFlag.self, forKey: .inboundEMSNotifications)) ?? nil
        firstLogin = (try? container.decodeIfPresent(UserSettingFlag.self, forKey: .firstLogin)?.boolValue) ?? true
    }
}

struct ProfileOptionsResponse: Decodable {
    let user: User
    let readonly: ProfileReadonly
    let selectedStateId: Int?
    let selectedCountyName: String?
    let states: [ProfileState]
    let counties: [ProfileCounty]

    enum CodingKeys: String, CodingKey {
        case user
        case readonly
        case selectedStateId = "selected_state_id"
        case selectedCountyName = "selected_county_name"
        case states
        case counties
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        user = try container.decode(User.self, forKey: .user)
        readonly = try container.decodeIfPresent(ProfileReadonly.self, forKey: .readonly) ?? ProfileReadonly.empty
        selectedStateId = try container.decodeFirstInt(forKey: .selectedStateId)
        selectedCountyName = try container.decodeFirstString(for: [.selectedCountyName])
        states = (try? container.decodeIfPresent([ProfileState].self, forKey: .states)) ?? []
        counties = (try? container.decodeIfPresent([ProfileCounty].self, forKey: .counties)) ?? []
    }
}

struct ProfileReadonly: Decodable {
    let name: String
    let email: String
    let team: String
    let role: String

    static let empty = ProfileReadonly(name: "", email: "", team: "No team assigned", role: "")

    enum CodingKeys: String, CodingKey {
        case name
        case email
        case team
        case role
    }

    init(name: String, email: String, team: String, role: String) {
        self.name = name
        self.email = email
        self.team = team
        self.role = role
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeFirstString(for: [.name]) ?? ""
        email = try container.decodeFirstString(for: [.email]) ?? ""
        team = try container.decodeFirstString(for: [.team]) ?? "No team assigned"
        role = try container.decodeFirstString(for: [.role]) ?? ""
    }
}

struct ProfileState: Decodable {
    let id: Int
    let name: String
    let abbreviation: String

    enum CodingKeys: String, CodingKey {
        case legacyId = "id"
        case id = "state_id"
        case name
        case abbreviation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFirstInt(forKey: .id) ?? container.decodeFirstInt(forKey: .legacyId) ?? 0
        name = try container.decodeFirstString(for: [.name]) ?? "Unknown State"
        abbreviation = try container.decodeFirstString(for: [.abbreviation]) ?? ""
    }
}

struct ProfileCounty: Decodable {
    let id: Int
    let stateId: Int
    let name: String
    let region: String?

    enum CodingKeys: String, CodingKey {
        case legacyId = "id"
        case id = "county_id"
        case stateId = "state_id"
        case name
        case region
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFirstInt(forKey: .id) ?? container.decodeFirstInt(forKey: .legacyId) ?? 0
        stateId = try container.decodeFirstInt(forKey: .stateId) ?? 0
        name = try container.decodeFirstString(for: [.name]) ?? "Unknown County"
        region = try container.decodeFirstString(for: [.region])
    }
}

struct ProfileUpdateRequest {
    let firstName: String?
    let lastName: String?
    let addressA: String
    let addressB: String
    let city: String
    let zip: String
    let stateId: Int
    let countyName: String
    let cellphone: String
    let avatarData: Data?
}

struct UserSettingFlag: Codable {
    let boolValue: Bool

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let value = try? container.decode(Bool.self) {
            boolValue = value
        } else if let value = try? container.decode(Int.self) {
            boolValue = value != 0
        } else if let value = try? container.decode(String.self) {
            boolValue = ["1", "true", "yes", "on"].contains(value.lowercased())
        } else {
            boolValue = false
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(boolValue)
    }
}

struct UserNotificationSettings: Encodable {
    let cardiacNotifications: Bool
    let traumaNotifications: Bool
    let strokeNotifications: Bool
    let inboundEMSNotifications: Bool

    enum CodingKeys: String, CodingKey {
        case cardiacNotifications = "cardiac_notifications"
        case traumaNotifications = "trauma_notifications"
        case strokeNotifications = "stroke_notifications"
        case inboundEMSNotifications = "inbound_ems_notifications"
    }
}

struct LoginResponse: Decodable {
    let token: String
    let user: User
}

struct PasskeyOptionsResponse: Decodable {
    let publicKey: PasskeyPublicKeyOptions
}

struct PasskeyPublicKeyOptions: Decodable {
    let challenge: String
    let rp: PasskeyRelyingParty?
    let rpId: String?
    let user: PasskeyUser?

    enum CodingKeys: String, CodingKey {
        case challenge
        case rp
        case rpId
        case user
    }
}

struct PasskeyRelyingParty: Decodable {
    let id: String
    let name: String?
}

struct PasskeyUser: Decodable {
    let id: String
    let name: String
    let displayName: String
}

struct PasskeyRegistrationResponse {
    let id: String
    let rawId: String
    let clientDataJSON: String
    let attestationObject: String
    let name: String?
}

struct PasskeyAuthenticationResponse {
    let rawId: String
    let clientDataJSON: String
    let authenticatorData: String
    let signature: String
}

struct RegisterResponse: Decodable {
    let message: String
}

struct DashboardResponse: Decodable {
    let mode: String?
    let title: String
    let subtitle: String
    let count: Int
    let patients: [DashboardPatient]
    let rooms: [HousekeepingRoom]
    let statuses: [BedBoardStatusOption]?
    let adminMetrics: [DashboardAdminMetric]
    let adminSections: [DashboardAdminSection]
    let hasActiveConsult: Bool
    let activeConsultRequestId: Int?
    let activeConsultPatientId: Int?

    enum CodingKeys: String, CodingKey {
        case mode
        case title
        case subtitle
        case count
        case patients
        case rooms
        case statuses
        case adminMetrics
        case adminSections
        case hasActiveConsult
        case activeConsultRequestId
        case activeConsultPatientId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = try container.decodeIfPresent(String.self, forKey: .mode)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "Dashboard"
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        count = try container.decodeIfPresent(Int.self, forKey: .count) ?? 0
        patients = try container.decodeIfPresent([DashboardPatient].self, forKey: .patients) ?? []
        rooms = try container.decodeIfPresent([HousekeepingRoom].self, forKey: .rooms) ?? []
        statuses = try container.decodeIfPresent([BedBoardStatusOption].self, forKey: .statuses)
        adminMetrics = try container.decodeIfPresent([DashboardAdminMetric].self, forKey: .adminMetrics) ?? []
        adminSections = try container.decodeIfPresent([DashboardAdminSection].self, forKey: .adminSections) ?? []
        hasActiveConsult = try container.decodeIfPresent(Bool.self, forKey: .hasActiveConsult) ?? false
        activeConsultRequestId = try container.decodeIfPresent(Int.self, forKey: .activeConsultRequestId)
        activeConsultPatientId = try container.decodeIfPresent(Int.self, forKey: .activeConsultPatientId)
    }
}

struct DashboardAdminMetric: Decodable {
    let label: String
    let value: String
    let detail: String?

    enum CodingKeys: String, CodingKey {
        case label
        case value
        case detail
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? "Metric"
        value = try container.decodeFirstString(for: [.value]) ?? "0"
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
    }
}

struct DashboardAdminSection: Decodable {
    let title: String
    let badge: String?
    let items: [DashboardAdminItem]
}

struct DashboardAdminItem: Decodable {
    let title: String
    let subtitle: String?
    let badge: String?
}

struct DashboardPatient: Decodable {
    let id: Int
    let priority: Int
    let complaint: String
    let status: String
    let teamUnit: String
    let transportType: String
    let eta: String
    let room: String
    let roomAssigned: Bool
    let narrative: String
    let alerts: [String]
    let hasRecentChat: Bool
    let canAcknowledge: Bool
    let vitals: [DashboardVital]
}

struct DashboardVital: Decodable {
    let label: String
    let value: String
}

struct HousekeepingRoom: Decodable {
    let id: Int
    let name: String
    let zone: String
    let zoneColor: String?
    let status: String
    let statusStartedAt: TimeInterval?
    let detail: String?
    let needsAttention: Bool
}

struct RealtimeConfig: Decodable {
    let key: String
    let cluster: String
    let host: String
    let scheme: String
    let port: Int
    let channels: [String]
}

struct BroadcastAuthResponse: Decodable {
    let auth: String
}

struct PatientListResponse: Decodable {
    let patients: [PatientSummary]
}

struct PatientDetailResponse: Decodable {
    let patient: PatientDetail
}

struct PatientChatResponse: Decodable {
    let canSend: Bool
    let messages: [PatientChatMessage]
}

struct DiversionResponse: Decodable {
    let diversions: [DiversionHospital]
}

struct DiversionUpdateResponse: Decodable {
    let diversion: DiversionHospital
}

struct BedBoardResponse: Decodable {
    let title: String
    let subtitle: String
    let canEdit: Bool
    let selectedTeamId: Int?
    let hospitals: [BedBoardHospital]
    let beds: [BedBoardBed]
    let statuses: [BedBoardStatusOption]

    init(title: String, subtitle: String, canEdit: Bool, beds: [BedBoardBed], statuses: [BedBoardStatusOption]) {
        self.title = title
        self.subtitle = subtitle
        self.canEdit = canEdit
        self.selectedTeamId = nil
        self.hospitals = []
        self.beds = beds
        self.statuses = statuses
    }

    enum CodingKeys: String, CodingKey {
        case title
        case subtitle
        case canEdit
        case selectedTeamId
        case hospitals
        case beds
        case rooms
        case statuses
        case statusOptions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "Bed Board"
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle) ?? "Current bed availability and status."
        canEdit = try container.decodeIfPresent(Bool.self, forKey: .canEdit) ?? false
        selectedTeamId = try container.decodeIfPresent(Int.self, forKey: .selectedTeamId)
        hospitals = try container.decodeIfPresent([BedBoardHospital].self, forKey: .hospitals) ?? []
        beds = try container.decodeIfPresent([BedBoardBed].self, forKey: .beds)
            ?? container.decodeIfPresent([BedBoardBed].self, forKey: .rooms)
            ?? []
        statuses = try container.decodeIfPresent([BedBoardStatusOption].self, forKey: .statuses)
            ?? container.decodeIfPresent([BedBoardStatusOption].self, forKey: .statusOptions)
            ?? BedBoardStatusOption.defaults
    }
}

struct BedBoardHospital: Decodable {
    let id: Int
    let name: String
    let state: String?
    let region: String?

    var detailText: String? {
        let value = [region, state]
            .compactMap { value in
                let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed?.isEmpty == false ? trimmed : nil
            }
            .joined(separator: " - ")

        return value.isEmpty ? nil : value
    }
}

struct BedBoardBed: Decodable {
    let id: Int
    let name: String
    let group: String
    let groupColor: String?
    let status: BedBoardStatusValue
    let statusLabel: String
    let statusStartedAt: TimeInterval?
    let patientSummary: String?
    let detail: String?
    let editable: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case label
        case room
        case roomName
        case group
        case groupColor
        case groupColorSnake = "group_color"
        case unit
        case section
        case status
        case statusCode
        case statusLabel
        case statusStartedAt
        case patient
        case patientSummary
        case detail
        case notes
        case editable
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        name = try container.decodeFirstString(for: [.name, .label, .room, .roomName]) ?? "Bed"
        group = try container.decodeFirstString(for: [.group, .unit, .section]) ?? "Beds"
        groupColor = try container.decodeIfPresent(String.self, forKey: .groupColor)
            ?? container.decodeIfPresent(String.self, forKey: .groupColorSnake)
        status = try container.decodeIfPresent(BedBoardStatusValue.self, forKey: .status)
            ?? container.decodeIfPresent(BedBoardStatusValue.self, forKey: .statusCode)
            ?? .string("available")
        statusLabel = try container.decodeFirstString(for: [.statusLabel, .status]) ?? status.displayText
        statusStartedAt = try container.decodeFirstTimeInterval(forKey: .statusStartedAt)
        patientSummary = try container.decodeFirstString(for: [.patientSummary, .patient])
        detail = try container.decodeFirstString(for: [.detail, .notes])
        editable = try container.decodeIfPresent(Bool.self, forKey: .editable)
    }
}

struct BedBoardStatusOption: Decodable {
    let label: String
    let value: BedBoardStatusValue

    enum CodingKeys: String, CodingKey {
        case label
        case name
        case title
        case value
        case status
        case id
    }

    init(label: String, value: BedBoardStatusValue) {
        self.label = label
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        label = try container.decodeFirstString(for: [.label, .name, .title]) ?? "Status"
        value = try container.decodeIfPresent(BedBoardStatusValue.self, forKey: .value)
            ?? container.decodeIfPresent(BedBoardStatusValue.self, forKey: .status)
            ?? container.decodeIfPresent(BedBoardStatusValue.self, forKey: .id)
            ?? .string(label)
    }

    static let defaults: [BedBoardStatusOption] = [
        BedBoardStatusOption(label: "Clean", value: .string("Clean")),
        BedBoardStatusOption(label: "Dirty", value: .string("Dirty")),
        BedBoardStatusOption(label: "In Process", value: .string("In Process")),
        BedBoardStatusOption(label: "Occupied", value: .string("Occupied")),
        BedBoardStatusOption(label: "Dispo", value: .string("Dispo")),
        BedBoardStatusOption(label: "Decon", value: .string("Decon")),
        BedBoardStatusOption(label: "Ambulance", value: .string("Ambulance"))
    ]
}

enum BedBoardStatusValue: Codable, Equatable {
    case int(Int)
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else {
            self = .string((try? container.decode(String.self)) ?? "")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        }
    }

    var displayText: String {
        switch self {
        case .int(let value):
            return "Status \(value)"
        case .string(let value):
            return value
                .replacingOccurrences(of: "_", with: " ")
                .split(separator: " ")
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: " ")
        }
    }
}

struct PatientCreateOptionsResponse: Decodable {
    let role: String
    let mode: String
    let attachedUnitId: Int?
    let teams: PatientCreateTeams
    let complaints: [PatientCreateComplaint]
    let associatedSymptoms: [String]
    let interventions: [String]
}

struct PatientCreateTeams: Decodable {
    let hospitals: [PatientCreateHospital]
    let prehospital: [PatientCreateTransportTeam]
}

struct PatientCreateHospital: Decodable {
    let id: Int
    let name: String
    let diversionSummary: String
    let diversionIsRed: Bool
}

struct PatientCreateTransportTeam: Decodable {
    let id: Int
    let name: String
    let units: [PatientCreateUnit]
}

struct PatientCreateUnit: Decodable {
    let id: Int
    let name: String
    let transportMethod: String
}

struct CommunicationRequestResponse: Decodable {
    let status: String
    let communicationRequestId: Int?
    let patientId: Int?
    let message: String?
    let channel: RadioChannel?

    enum CodingKeys: String, CodingKey {
        case status
        case communicationRequestId
        case communicationRequestIdSnake = "communication_request_id"
        case patientId
        case patientIdSnake = "patient_id"
        case message
        case channel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        communicationRequestId = try container.decodeIfPresent(Int.self, forKey: .communicationRequestId)
            ?? container.decodeIfPresent(Int.self, forKey: .communicationRequestIdSnake)
        patientId = try container.decodeIfPresent(Int.self, forKey: .patientId)
            ?? container.decodeIfPresent(Int.self, forKey: .patientIdSnake)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        channel = try container.decodeIfPresent(RadioChannel.self, forKey: .channel)
    }
}

struct CommunicationAnswerResponse: Decodable {
    let status: String
    let patientId: Int?
    let channel: RadioChannel?
    let mode: String?
    let physicianConsultScreen: Bool

    enum CodingKeys: String, CodingKey {
        case status
        case patientId
        case patientIdSnake = "patient_id"
        case channel
        case mode
        case physicianConsultScreen
        case physicianConsultScreenSnake = "physician_consult_screen"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        patientId = try container.decodeIfPresent(Int.self, forKey: .patientId)
            ?? container.decodeIfPresent(Int.self, forKey: .patientIdSnake)
        channel = try container.decodeIfPresent(RadioChannel.self, forKey: .channel)
        mode = try container.decodeIfPresent(String.self, forKey: .mode)
        physicianConsultScreen = try container.decodeIfPresent(Bool.self, forKey: .physicianConsultScreen)
            ?? container.decodeIfPresent(Bool.self, forKey: .physicianConsultScreenSnake)
            ?? false
    }
}

struct PendingCommunicationRequestPayload: Decodable {
    let id: Int
    let type: String
    let patientId: Int?
    let requiresAnswer: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case patientId
        case patientIdSnake = "patient_id"
        case requiresAnswer
        case requiresAnswerSnake = "requires_answer"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        type = try container.decode(String.self, forKey: .type)
        patientId = try container.decodeIfPresent(Int.self, forKey: .patientId)
            ?? container.decodeIfPresent(Int.self, forKey: .patientIdSnake)
        requiresAnswer = try container.decodeIfPresent(Bool.self, forKey: .requiresAnswer)
            ?? container.decodeIfPresent(Bool.self, forKey: .requiresAnswerSnake)
            ?? false
    }
}

struct CommunicationDeclineResponse: Decodable {
    let status: String
    let patientId: Int?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status
        case patientId
        case patientIdSnake = "patient_id"
        case message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        patientId = try container.decodeIfPresent(Int.self, forKey: .patientId)
            ?? container.decodeIfPresent(Int.self, forKey: .patientIdSnake)
        message = try container.decodeIfPresent(String.self, forKey: .message)
    }
}

struct PatientCreateComplaint: Decodable {
    let id: Int
    let name: String
    let questions: [PatientCreateQuestion]
}

struct PatientCreateQuestion: Decodable {
    let id: Int
    let text: String
    let inputType: String
    let parentOptionId: Int?
    let options: [PatientCreateQuestionOption]
}

struct PatientCreateQuestionOption: Decodable {
    let id: Int
    let text: String
}

struct UnitOptionsResponse: Decodable {
    let currentUnitId: Int?
    let units: [UnitOption]
}

struct UnitAssignmentResponse: Decodable {
    let user: User
    let unit: UnitOption
}

struct UnitOption: Decodable {
    let id: Int
    let name: String
    let transportMethod: String
}

struct DiversionHospital: Decodable {
    let id: Int
    let teamId: Int
    let teamName: String
    let region: String
    let canEdit: Bool
    let services: [DiversionService]
}

struct DiversionService: Decodable {
    let field: String
    let label: String
    let status: Int
    let statusLabel: String
    let editable: Bool
}

struct PatientChatMessage: Decodable {
    let id: Int
    let patientId: Int
    let fromId: Int
    let fromName: String
    let fromTeam: String?
    let body: String
    let type: String
    let mediaUrl: String?
    let createdAt: String
    let mine: Bool
    let system: Bool
}

struct PatientAmbulanceLocation: Decodable {
    let latitude: Double
    let longitude: Double
    let label: String
    let detail: String?
    let updatedAt: String?
}

struct PatientSummary: Decodable {
    let id: Int
    let priority: Int
    let complaint: String
    let status: String
    let statusCode: Int
    let age: String
    let gender: String
    let transport: String
    let receivingFacility: String
    let room: String
    let eta: String
    let createdAt: String
    let alerts: [String]
}

struct PatientDetail: Decodable {
    let id: Int
    let priority: Int
    let complaint: String
    let complaintId: Int?
    let status: String
    let statusCode: Int
    let age: String
    let ageValue: Int?
    let ageSelector: String?
    let gender: String
    let transport: String
    let receivingFacility: String
    let receiveTeamId: Int?
    let room: String
    let roomId: Int?
    let eta: String
    let createdAt: String
    let alerts: [String]
    let transportType: String
    let narrative: String
    let associatedSymptoms: [String]
    let interventions: [String]
    let vitals: [DashboardVital]
    let careTeam: [String]
    let canEdit: Bool
    let canEditClinical: Bool
    let canEditRoom: Bool
    let activeConsultRequestId: Int?
    let hasActiveConsult: Bool
    let canCompleteConsult: Bool
    let canCancelConsult: Bool
    let ambulanceLocation: PatientAmbulanceLocation?

    enum CodingKeys: String, CodingKey {
        case id
        case priority
        case complaint
        case complaintId
        case status
        case statusCode
        case age
        case ageValue
        case ageSelector
        case gender
        case transport
        case receivingFacility
        case receiveTeamId
        case room
        case roomId
        case eta
        case createdAt
        case alerts
        case transportType
        case narrative
        case associatedSymptoms
        case interventions
        case vitals
        case careTeam
        case canEdit
        case canEditClinical
        case canEditRoom
        case activeConsultRequestId
        case hasActiveConsult
        case canCompleteConsult
        case canCancelConsult
        case ambulanceLocation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        priority = try container.decode(Int.self, forKey: .priority)
        complaint = try container.decode(String.self, forKey: .complaint)
        complaintId = try container.decodeIfPresent(Int.self, forKey: .complaintId)
        status = try container.decode(String.self, forKey: .status)
        statusCode = try container.decode(Int.self, forKey: .statusCode)
        age = try container.decode(String.self, forKey: .age)
        ageValue = try container.decodeIfPresent(Int.self, forKey: .ageValue)
        ageSelector = try container.decodeIfPresent(String.self, forKey: .ageSelector)
        gender = try container.decode(String.self, forKey: .gender)
        transport = try container.decode(String.self, forKey: .transport)
        receivingFacility = try container.decode(String.self, forKey: .receivingFacility)
        receiveTeamId = try container.decodeIfPresent(Int.self, forKey: .receiveTeamId)
        room = try container.decode(String.self, forKey: .room)
        roomId = try container.decodeIfPresent(Int.self, forKey: .roomId)
        eta = try container.decode(String.self, forKey: .eta)
        createdAt = try container.decode(String.self, forKey: .createdAt)
        alerts = try container.decodeIfPresent([String].self, forKey: .alerts) ?? []
        transportType = try container.decode(String.self, forKey: .transportType)
        narrative = try container.decode(String.self, forKey: .narrative)
        associatedSymptoms = try container.decodeIfPresent([String].self, forKey: .associatedSymptoms) ?? []
        interventions = try container.decodeIfPresent([String].self, forKey: .interventions) ?? []
        vitals = try container.decodeIfPresent([DashboardVital].self, forKey: .vitals) ?? []
        careTeam = try container.decodeIfPresent([String].self, forKey: .careTeam) ?? []
        canEdit = try container.decodeIfPresent(Bool.self, forKey: .canEdit) ?? false
        canEditClinical = try container.decodeIfPresent(Bool.self, forKey: .canEditClinical) ?? canEdit
        canEditRoom = try container.decodeIfPresent(Bool.self, forKey: .canEditRoom) ?? false
        activeConsultRequestId = try container.decodeIfPresent(Int.self, forKey: .activeConsultRequestId)
        hasActiveConsult = try container.decodeIfPresent(Bool.self, forKey: .hasActiveConsult) ?? false
        canCompleteConsult = try container.decodeIfPresent(Bool.self, forKey: .canCompleteConsult) ?? false
        canCancelConsult = try container.decodeIfPresent(Bool.self, forKey: .canCancelConsult) ?? false
        ambulanceLocation = try container.decodeIfPresent(PatientAmbulanceLocation.self, forKey: .ambulanceLocation)
    }
}

final class StatCommAPI {
    static let shared = StatCommAPI()

    private let baseURL = URL(string: "https://app.statcomm.net/api")!

    private init() {}

    func login(email: String, password: String) async throws -> LoginResponse {
        let url = baseURL.appendingPathComponent("login")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "email": email,
            "password": password
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StatCommAPIError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw StatCommAPIError.httpError(httpResponse.statusCode, message)
        }

        let loginResponse = try JSONDecoder().decode(LoginResponse.self, from: data)
        SecureStore.loginToken = loginResponse.token
        storeUser(loginResponse.user)

        return loginResponse
    }

    func beginPasskeyAuthentication(email: String) async throws -> PasskeyOptionsResponse {
        var request = URLRequest(url: baseURL.appendingPathComponent("passkeys/authentication/options"))
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        return try JSONDecoder().decode(PasskeyOptionsResponse.self, from: data)
    }

    func finishPasskeyAuthentication(_ credential: PasskeyAuthenticationResponse) async throws -> LoginResponse {
        var request = URLRequest(url: baseURL.appendingPathComponent("passkeys/authentication"))
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "rawId": credential.rawId,
            "response": [
                "clientDataJSON": credential.clientDataJSON,
                "authenticatorData": credential.authenticatorData,
                "signature": credential.signature
            ]
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        let loginResponse = try JSONDecoder().decode(LoginResponse.self, from: data)
        SecureStore.loginToken = loginResponse.token
        storeUser(loginResponse.user)
        return loginResponse
    }

    func beginPasskeyRegistration() async throws -> PasskeyOptionsResponse {
        var request = try authorizedRequest(path: "passkeys/registration/options", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        return try JSONDecoder().decode(PasskeyOptionsResponse.self, from: data)
    }

    func finishPasskeyRegistration(_ credential: PasskeyRegistrationResponse) async throws {
        var request = try authorizedRequest(path: "passkeys/registration", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "id": credential.id,
            "rawId": credential.rawId,
            "response": [
                "clientDataJSON": credential.clientDataJSON,
                "attestationObject": credential.attestationObject
            ]
        ]
        if let name = credential.name {
            body["name"] = name
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
    }

    func register(email: String, password: String, passwordConfirmation: String, avatarData: Data?) async throws -> RegisterResponse {
        let boundary = "statcomm-\(UUID().uuidString)"
        let url = baseURL.appendingPathComponent("register")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = multipartBody(
            boundary: boundary,
            fields: [
                "email": email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                "password": password,
                "password_confirmation": passwordConfirmation,
                "terms": "1"
            ],
            file: avatarData.map {
                MultipartFile(fieldName: "avatar", fileName: "avatar.jpg", mimeType: "image/jpeg", data: $0)
            }
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data, allowedStatusCodes: [201])

        return try JSONDecoder().decode(RegisterResponse.self, from: data)
    }

    func validateToken() async -> Bool {
        guard let token = SecureStore.loginToken else { return false }

        let url = baseURL.appendingPathComponent("validate-token")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let isValid = (response as? HTTPURLResponse)?.statusCode == 200
            if isValid {
                _ = try? await refreshCurrentUser()
            }
            return isValid
        } catch {
            return false
        }
    }

    @discardableResult
    func refreshCurrentUser() async throws -> User {
        let request = try authorizedRequest(path: "user", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        let user = try JSONDecoder().decode(User.self, from: data)
        storeUser(user)
        return user
    }

    @discardableResult
    func updateCurrentUserSettings(_ settings: UserNotificationSettings) async throws -> User {
        var request = try authorizedRequest(path: "user/settings", method: "PATCH")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(settings)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        let user = try JSONDecoder().decode(User.self, from: data)
        storeUser(user)
        return user
    }

    func fetchProfileOptions(stateId: Int? = nil, completion: Bool = false) async throws -> ProfileOptionsResponse {
        let basePath = completion ? "native/complete-profile/options" : "user/profile-options"
        let path = stateId.map { "\(basePath)?state_id=\($0)" } ?? basePath
        let request = try authorizedRequest(path: path, method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        let decoded = try JSONDecoder().decode(ProfileOptionsResponse.self, from: data)
        storeUser(decoded.user)
        return decoded
    }

    @discardableResult
    func updateCurrentUserProfile(_ profile: ProfileUpdateRequest, completion: Bool = false) async throws -> User {
        let boundary = "statcomm-\(UUID().uuidString)"
        var request = try authorizedRequest(path: completion ? "native/complete-profile" : "user/profile", method: "POST")
        request.setValue("Bearer \(SecureStore.loginToken ?? "")", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var fields = [
            "address_a": profile.addressA,
            "address_b": profile.addressB,
            "city": profile.city,
            "zip": profile.zip,
            "state": String(profile.stateId),
            "county": profile.countyName,
            "cellphone": profile.cellphone,
        ]
        if let firstName = profile.firstName {
            fields["first_name"] = firstName
        }
        if let lastName = profile.lastName {
            fields["last_name"] = lastName
        }
        request.httpBody = multipartBody(
            boundary: boundary,
            fields: fields,
            file: profile.avatarData.map {
                MultipartFile(fieldName: "avatar", fileName: "avatar.jpg", mimeType: "image/jpeg", data: $0)
            }
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        let user = try JSONDecoder().decode(User.self, from: data)
        storeUser(user)
        return user
    }

    private func storeUser(_ user: User) {
        let defaults = UserDefaults.standard
        defaults.set(user.id, forKey: "userId")
        defaults.set(user.role, forKey: "userRole")
        defaults.set(user.email, forKey: "userEmail")
        defaults.set(user.firstName, forKey: "userFirstName")
        defaults.set(user.lastName, forKey: "userLastName")
        defaults.set(user.avatarUrl, forKey: "userAvatarUrl")
        defaults.set(user.addressA, forKey: "userAddressA")
        defaults.set(user.addressB, forKey: "userAddressB")
        defaults.set(user.city, forKey: "userCity")
        defaults.set(user.state, forKey: "userState")
        defaults.set(user.county, forKey: "userCounty")
        defaults.set(user.zip, forKey: "userZip")
        defaults.set(user.cellphone, forKey: "userCellphone")
        defaults.set(user.attachedUnitId, forKey: "userAttachedUnitId")
        defaults.set(!user.firstLogin, forKey: "userNeedsProfileCompletion")
        if let defaultRadioChannel = user.defaultRadioChannel {
            defaults.set(defaultRadioChannel, forKey: "radioChannel")
        }
        if let traumaNotifications = user.traumaNotifications {
            defaults.set(traumaNotifications.boolValue, forKey: "userTraumaNotifications")
        }
        if let cardiacNotifications = user.cardiacNotifications {
            defaults.set(cardiacNotifications.boolValue, forKey: "userCardiacNotifications")
        }
        if let strokeNotifications = user.strokeNotifications {
            defaults.set(strokeNotifications.boolValue, forKey: "userStrokeNotifications")
        }
        if let inboundEMSNotifications = user.inboundEMSNotifications {
            defaults.set(inboundEMSNotifications.boolValue, forKey: "userInboundEMSNotifications")
        }
        PushNotificationCoordinator.syncExternalUserId()
    }

    func fetchDashboard() async throws -> DashboardResponse {
        guard let token = SecureStore.loginToken else {
            throw StatCommAPIError.invalidResponse
        }

        let url = baseURL.appendingPathComponent("native/dashboard")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StatCommAPIError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw StatCommAPIError.httpError(httpResponse.statusCode, message)
        }

        return try JSONDecoder().decode(DashboardResponse.self, from: data)
    }

    func updateHousekeepingRoom(roomId: Int, status: String) async throws -> DashboardResponse {
        var request = try authorizedRequest(path: "native/housekeeping/rooms/\(roomId)", method: "PATCH")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["status": status])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(DashboardResponse.self, from: data)
    }

    func fetchRealtimeConfig() async throws -> RealtimeConfig {
        let request = try authorizedRequest(path: "native/realtime", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(RealtimeConfig.self, from: data)
    }

    func authorizeRealtimeChannel(socketId: String, channelName: String) async throws -> BroadcastAuthResponse {
        var request = try authorizedRequest(path: "native/broadcasting/auth", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "socket_id": socketId,
            "channel_name": channelName
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(BroadcastAuthResponse.self, from: data)
    }

    func fetchUnitOptions() async throws -> UnitOptionsResponse {
        let request = try authorizedRequest(path: "native/units", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(UnitOptionsResponse.self, from: data)
    }

    func assignUnit(unitId: Int, shiftLength: Int) async throws -> UnitAssignmentResponse {
        var request = try authorizedRequest(path: "native/unit-assignment", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(UnitAssignmentRequest(unitId: unitId, shiftLength: shiftLength))

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        let assignment = try JSONDecoder().decode(UnitAssignmentResponse.self, from: data)
        storeUser(assignment.user)
        UserDefaults.standard.set(assignment.unit.name, forKey: "userAttachedUnitName")
        return assignment
    }

    func fetchPatients(search: String = "") async throws -> PatientListResponse {
        var path = "patients"
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let encoded = search.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? search
            path += "?search=\(encoded)"
        }

        let request = try authorizedRequest(path: path, method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(PatientListResponse.self, from: data)
    }

    func fetchPatientCreateOptions() async throws -> PatientCreateOptionsResponse {
        let request = try authorizedRequest(path: "patients/create-options", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(PatientCreateOptionsResponse.self, from: data)
    }

    func createPatient(_ requestBody: NewPatientRequest) async throws -> PatientDetailResponse {
        var request = try authorizedRequest(path: "patients", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(requestBody)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data, allowedStatusCodes: [200, 201])

        return try JSONDecoder().decode(PatientDetailResponse.self, from: data)
    }

    func fetchPatient(id: Int) async throws -> PatientDetailResponse {
        let request = try authorizedRequest(path: "patients/\(id)", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(PatientDetailResponse.self, from: data)
    }

    func fetchPatientChat(patientId: Int) async throws -> PatientChatResponse {
        let request = try authorizedRequest(path: "patients/\(patientId)/chat", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(PatientChatResponse.self, from: data)
    }

    func sendPatientChat(patientId: Int, message: String) async throws -> PatientChatResponse {
        var request = try authorizedRequest(path: "patients/\(patientId)/chat", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["message": message])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data, allowedStatusCodes: [200, 201])

        return try JSONDecoder().decode(PatientChatResponse.self, from: data)
    }

    func uploadPatientMedia(patientId: Int, imageData: Data, fileName: String = "patient-image.jpg") async throws -> PatientChatResponse {
        let boundary = "statcomm-\(UUID().uuidString)"
        var request = try authorizedRequest(path: "patients/\(patientId)/media", method: "POST")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = multipartBody(
            boundary: boundary,
            fields: [:],
            file: MultipartFile(fieldName: "mediaUpload", fileName: fileName, mimeType: "image/jpeg", data: imageData)
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data, allowedStatusCodes: [200, 201])

        return try JSONDecoder().decode(PatientChatResponse.self, from: data)
    }

    func updatePatient(id: Int, field: String, value: EncodableValue) async throws -> PatientDetailResponse {
        var request = try authorizedRequest(path: "patients/\(id)", method: "PATCH")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(PatientUpdateRequest(field: field, value: value))

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(PatientDetailResponse.self, from: data)
    }

    func acknowledgePatient(id: Int) async throws -> PatientDetailResponse {
        var request = try authorizedRequest(path: "patients/\(id)/acknowledge", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(PatientDetailResponse.self, from: data)
    }

    func addVitals(patientId: Int, vitals: NewVitals) async throws -> PatientDetailResponse {
        var request = try authorizedRequest(path: "patients/\(patientId)/vitals", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(vitals)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data, allowedStatusCodes: [200, 201])

        return try JSONDecoder().decode(PatientDetailResponse.self, from: data)
    }

    func requestConsult(receiveTeamId: Int, patientId: Int? = nil) async throws -> CommunicationRequestResponse {
        try await createCommunicationRequest(path: "native/communication/consult", receiveTeamId: receiveTeamId, patientId: patientId)
    }

    func requestVerbalReport(receiveTeamId: Int, patientId: Int? = nil) async throws -> CommunicationRequestResponse {
        try await createCommunicationRequest(path: "native/communication/verbal-report", receiveTeamId: receiveTeamId, patientId: patientId)
    }

    func answerCommunicationRequest(id: Int) async throws -> CommunicationAnswerResponse {
        var request = try authorizedRequest(path: "native/communication/\(id)/answer", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(CommunicationAnswerResponse.self, from: data)
    }

    func fetchPendingCommunicationRequests() async throws -> [PendingCommunicationRequestPayload] {
        let request = try authorizedRequest(path: "native/communication/pending", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode([PendingCommunicationRequestPayload].self, from: data)
    }

    func declineCommunicationRequest(id: Int) async throws -> CommunicationDeclineResponse {
        var request = try authorizedRequest(path: "native/communication/\(id)/decline", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(CommunicationDeclineResponse.self, from: data)
    }

    func completeCommunicationRequest(id: Int) async throws -> CommunicationRequestResponse {
        var request = try authorizedRequest(path: "native/communication/\(id)/complete", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(CommunicationRequestResponse.self, from: data)
    }

    func cancelCommunicationRequest(id: Int) async throws -> CommunicationRequestResponse {
        var request = try authorizedRequest(path: "native/communication/\(id)/cancel", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(CommunicationRequestResponse.self, from: data)
    }

    private func createCommunicationRequest(path: String, receiveTeamId: Int, patientId: Int?) async throws -> CommunicationRequestResponse {
        var request = try authorizedRequest(path: path, method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(CommunicationRequestBody(receiveTeamId: receiveTeamId, patientId: patientId))

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data, allowedStatusCodes: [200, 201])

        return try JSONDecoder().decode(CommunicationRequestResponse.self, from: data)
    }

    func fetchDiversion() async throws -> DiversionResponse {
        let request = try authorizedRequest(path: "diversion", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(DiversionResponse.self, from: data)
    }

    func updateDiversion(diversionId: Int, field: String, value: Int) async throws -> DiversionUpdateResponse {
        var request = try authorizedRequest(path: "diversion/\(diversionId)", method: "PATCH")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(DiversionUpdateRequest(field: field, value: value))

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(DiversionUpdateResponse.self, from: data)
    }

    func fetchBedBoard(teamId: Int? = nil) async throws -> BedBoardResponse {
        let query = teamId.map { "?team_id=\($0)" } ?? ""
        do {
            return try await fetchBedBoard(path: "native/bed-board\(query)")
        } catch {
            return try await fetchBedBoard(path: "bed-board\(query)")
        }
    }

    private func fetchBedBoard(path: String) async throws -> BedBoardResponse {
        let request = try authorizedRequest(path: path, method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        if let response = try? JSONDecoder().decode(BedBoardResponse.self, from: data) {
            return response
        }

        let beds = try JSONDecoder().decode([BedBoardBed].self, from: data)
        return BedBoardResponse(title: "Bed Board", subtitle: "Current bed availability and status.", canEdit: false, beds: beds, statuses: BedBoardStatusOption.defaults)
    }

    func updateBedStatus(bedId: Int, status: BedBoardStatusValue, teamId: Int? = nil) async throws -> BedBoardResponse {
        let query = teamId.map { "?team_id=\($0)" } ?? ""
        do {
            return try await updateBedStatus(path: "native/bed-board/\(bedId)\(query)", status: status)
        } catch {
            return try await updateBedStatus(path: "bed-board/\(bedId)\(query)", status: status)
        }
    }

    private func updateBedStatus(path: String, status: BedBoardStatusValue) async throws -> BedBoardResponse {
        var request = try authorizedRequest(path: path, method: "PATCH")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(BedBoardUpdateRequest(status: status))

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode(BedBoardResponse.self, from: data)
    }

    func updateLocation(latitude: Double, longitude: Double) async throws {
        var request = try authorizedRequest(path: "update-location", method: "POST")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(LocationUpdateRequest(latitude: latitude, longitude: longitude))

        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
    }

    func fetchRadioChannels() async throws -> [RadioChannel] {
        let request = try authorizedRequest(path: "radio-channels", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        return try JSONDecoder().decode([RadioChannel].self, from: data)
    }

    func fetchLiveKitToken(channelId: String) async throws -> String {
        let encodedChannelId = channelId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? channelId
        let request = try authorizedRequest(path: "livekit/token?channel_id=\(encodedChannelId)", method: "GET")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)

        let decoded = try JSONDecoder().decode([String: String].self, from: data)
        guard let token = decoded["token"] else {
            throw StatCommAPIError.missingToken
        }

        return token
    }

    func sendHeartbeat() async throws {
        let request = try authorizedRequest(path: "heartbeat", method: "POST")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
    }

    private func authorizedRequest(path: String, method: String) throws -> URLRequest {
        guard let token = SecureStore.loginToken else {
            throw StatCommAPIError.invalidResponse
        }

        let apiRoot = baseURL.appendingPathComponent("")
        guard let url = URL(string: path, relativeTo: apiRoot)?.absoluteURL else {
            throw StatCommAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func validate(response: URLResponse, data: Data, allowedStatusCodes: Set<Int> = [200]) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StatCommAPIError.invalidResponse
        }

        guard allowedStatusCodes.contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw StatCommAPIError.httpError(httpResponse.statusCode, message)
        }
    }

    private func multipartBody(boundary: String, fields: [String: String], file: MultipartFile?) -> Data {
        var body = Data()
        let lineBreak = "\r\n"

        fields.forEach { key, value in
            body.appendString("--\(boundary)\(lineBreak)")
            body.appendString("Content-Disposition: form-data; name=\"\(key)\"\(lineBreak)\(lineBreak)")
            body.appendString("\(value)\(lineBreak)")
        }

        if let file {
            body.appendString("--\(boundary)\(lineBreak)")
            body.appendString("Content-Disposition: form-data; name=\"\(file.fieldName)\"; filename=\"\(file.fileName)\"\(lineBreak)")
            body.appendString("Content-Type: \(file.mimeType)\(lineBreak)\(lineBreak)")
            body.append(file.data)
            body.appendString(lineBreak)
        }

        body.appendString("--\(boundary)--\(lineBreak)")
        return body
    }
}

private struct MultipartFile {
    let fieldName: String
    let fileName: String
    let mimeType: String
    let data: Data
}

private extension Data {
    mutating func appendString(_ string: String) {
        append(Data(string.utf8))
    }
}

struct NewVitals: Encodable {
    let hr: Int
    let rr: Int
    let bpSys: Int
    let bpDia: Int
    let spo2: Int
    let o2Delivery: String
}

private struct CommunicationRequestBody: Encodable {
    let receiveTeamId: Int
    let patientId: Int?
}

struct NewPatientRequest: Encodable {
    let receiveTeamId: Int?
    let transportTeamId: Int?
    let transportUnitId: Int?
    let priority: Int
    let alerts: NewPatientAlerts
    let age: Int
    let ageSelector: String
    let gender: String
    let complaintId: Int
    let vitals: NewVitals
    let narrative: String
    let eta: String?
    let gcs: String?
    let airwayStatus: String?
    let circulatoryStatus: String?
    let associatedSymptoms: [String]
    let interventions: [String]
    let answers: [String: PatientAnswerValue]
}

struct NewPatientAlerts: Encodable {
    let trauma: Bool
    let stroke: Bool
    let cardiac: Bool
}

enum PatientAnswerValue: Encodable {
    case string(String)
    case strings([String])

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .strings(let values):
            try container.encode(values)
        }
    }
}

private struct PatientUpdateRequest: Encodable {
    let field: String
    let value: EncodableValue
}

private struct DiversionUpdateRequest: Encodable {
    let field: String
    let value: Int
}

private struct BedBoardUpdateRequest: Encodable {
    let status: BedBoardStatusValue
}

private struct UnitAssignmentRequest: Encodable {
    let unitId: Int
    let shiftLength: Int
}

private struct LocationUpdateRequest: Encodable {
    let latitude: Double
    let longitude: Double
}

private extension KeyedDecodingContainer {
    func decodeFirstInt(forKey key: Key) throws -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return value
        }

        if let value = try? decodeIfPresent(String.self, forKey: key), let intValue = Int(value) {
            return intValue
        }

        if let value = try? decodeIfPresent(Bool.self, forKey: key) {
            return value ? 1 : 0
        }

        return nil
    }

    func decodeFirstString(for keys: [Key]) throws -> String? {
        for key in keys {
            if let value = try? decodeIfPresent(String.self, forKey: key), !value.isEmpty {
                return value
            }

            if let value = try? decodeIfPresent(Int.self, forKey: key) {
                return String(value)
            }

            if let value = try? decodeIfPresent(Double.self, forKey: key) {
                return String(value)
            }

            if let value = try? decodeIfPresent(Bool.self, forKey: key) {
                return value ? "1" : "0"
            }
        }

        return nil
    }

    func decodeFirstTimeInterval(forKey key: Key) throws -> TimeInterval? {
        if let value = try decodeIfPresent(TimeInterval.self, forKey: key) {
            return value
        }

        if let value = try decodeIfPresent(String.self, forKey: key), let interval = TimeInterval(value) {
            return interval
        }

        return nil
    }
}

enum EncodableValue: Encodable {
    case int(Int)
    case string(String)
    case stringArray([String])
    case alerts(trauma: Bool, stroke: Bool, cardiac: Bool)
    case demographics(age: Int, ageUnit: String, gender: String)

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        case .stringArray(let value):
            try container.encode(value)
        case .alerts(let trauma, let stroke, let cardiac):
            try container.encode([
                "trauma": trauma,
                "stroke": stroke,
                "cardiac": cardiac
            ])
        case .demographics(let age, let ageUnit, let gender):
            try container.encode([
                "age": "\(age)",
                "ageUnit": ageUnit,
                "gender": gender
            ])
        }
    }
}

enum VerbalReportCooldown {
    static let duration: TimeInterval = 60
    private static let endDateKey = "verbalReportCooldownEndDate"

    static var remainingSeconds: Int {
        let endTimestamp = UserDefaults.standard.double(forKey: endDateKey)
        guard endTimestamp > 0 else { return 0 }

        let remaining = endTimestamp - Date().timeIntervalSince1970
        if remaining <= 0 {
            UserDefaults.standard.removeObject(forKey: endDateKey)
            return 0
        }

        return Int(ceil(remaining))
    }

    static var isActive: Bool {
        remainingSeconds > 0
    }

    static func start() {
        UserDefaults.standard.set(Date().addingTimeInterval(duration).timeIntervalSince1970, forKey: endDateKey)
    }
}
