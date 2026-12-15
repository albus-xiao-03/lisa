// PROOF ONLY — Credentials are substituted on outgoing connections only.
enum ProofConnectionFault {
    static func applied(_ fault: ProofFaultInjection, dialed: Bool) -> ProofFaultInjection {
        switch fault {
        case .unenrolledIdentity, .unenrolledOperationKey: dialed ? fault : .none
        default: fault
        }
    }
}
