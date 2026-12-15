// PROOF ONLY — Endpoints record components. Only the harness can pair different devices.
enum ProofRefusalEvidence: Sendable {
    case pass, fail, open, awaiting
    static func evaluate(
        check: ProofCellCheck, injected: Bool, fault: ProofFaultInjection,
        design: ProofDesign, dialed: Bool, authenticated: Bool, verdict: String?,
        ready: Bool, peerHello: Bool, unrosteredLeaf: Bool,
        ending: ProofSessionEnding.Exchange?, key: String?, frameAfterHeader: Bool
    ) -> Self {
        if injected {
            guard fault.check == check else { return .open }
            switch fault {
            case .wrongExporterBinding, .unenrolledOperationKey:
                if authenticated { return .fail }
                return verdict == ProofSessionEnding.negative ? .pass : .open
            case .unenrolledIdentity:
                if design == .a { return dialed && ready && peerHello ? .fail : .open }
                return dialed && key?.isEmpty == false ? .awaiting : .open
            case .oversizeFrameHeader:
                guard key?.isEmpty == false, ending == .sentHeader || ending == .endedAfterSending else { return .open }
                return frameAfterHeader ? .fail : .awaiting
            default: return .open
            }
        }
        guard fault == .none else { return .open }
        if check == .unenrolledRefused, design == .b, !dialed {
            if ready && unrosteredLeaf { return .fail }
            if key?.isEmpty == false { return .awaiting }
        }
        if check == .oversizeHeaderRefused, ending == .refusedHeader, key?.isEmpty == false { return .awaiting }
        return .open
    }
}
