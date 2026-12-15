// PROOF ONLY — Produces evidence from connection facts before any paired verdict.
enum ProofSessionEvidence {
    struct Draft {
        let check: String
        let status: ProofStatus
        let observed: String
        let details: [String: String]
    }

    static func drafts(_ report: ProofSessionReport, origin: ProofEvidenceOrigin, kind: String) -> [Draft] {
        var output: [Draft] = []
        var facts = ["kind": kind]
        facts["connectionID"] = report.connectionID
        facts["networkRole"] = report.networkRole
        facts["appliedFault"] = report.appliedFault
        facts["sessionCode"] = report.sessionCode
        facts["attemptCode"] = report.attemptCode
        facts["trialID"] = report.trialID
        facts["trialPin"] = report.trialPin
        facts["ending"] = report.ending
        facts["verdictOutcome"] = report.verdictOutcome
        facts["refusal"] = report.refusal
        facts["peerDeviceID"] = report.peerDeviceID
        facts["authenticated"] = String(report.authenticated)
        facts["readyLatchedAt"] = report.readyLatchedAt.map(String.init)
        facts["peerFrameAt"] = report.peerFrameAt.map(String.init)
        facts["frameAfterHeader"] = report.frameAfterHeader.map(String.init)
        facts["unrosteredLeaf"] = report.unrosteredLeaf.map(String.init)
        let ending = report.ending.flatMap(ProofSessionEnding.Exchange.init)
        func emit(
            _ check: ProofCellCheck, _ status: ProofStatus, _ text: String, _ type: String = "session",
            _ key: String? = nil
        ) {
            var details = facts
            details["kind"] = type
            details["key"] = key
            output.append(.init(check: check.rawValue, status: status, observed: text, details: details))
        }
        output.append(
            .init(check: "session", status: .notRunEnvironment, observed: report.refusal ?? kind, details: facts))
        guard let fault = report.appliedFault.flatMap(ProofFaultInjection.init), report.connectionID != nil,
            let role = report.networkRole
        else { return output }
        let design = origin.configuration.design
        let dialed = role == "initiator"
        if design == .a, origin.configuration.suitePolicy == .forwardSecretOnly,
            let suite = report.cipherSuiteRaw, suite != 0
        {
            let forward = DesignAPSKSuites.isForwardSecret(suite)
            if !forward || report.authenticated {
                emit(.forwardSecretSuite, forward ? .pass : .fail, "negotiated suite \(suite)")
            }
        }
        if let version = report.tlsVersionRaw, version != 0, let suite = report.cipherSuiteRaw, suite != 0 {
            if report.authenticated || version != (design == .a ? 0x0303 : 0x0304) {
                emit(
                    .tlsVersionAndSuite, version == (design == .a ? 0x0303 : 0x0304) ? .pass : .fail,
                    "TLS \(version), suite \(suite)")
            }
        }
        let observed: ProofCellCheck? =
            ending == .refusedHeader
            ? .oversizeHeaderRefused
            : (design == .b && !dialed && report.unrosteredLeaf == true ? .unenrolledRefused : nil)
        if let check = fault.check ?? observed {
            let injected = fault != .none
            let key = check == .unenrolledRefused ? report.trialPin : report.sessionCode ?? report.attemptCode
            let outcome = ProofRefusalEvidence.evaluate(
                check: check, injected: injected, fault: fault, design: design,
                dialed: dialed, authenticated: report.authenticated, verdict: report.verdictOutcome,
                ready: report.readyLatchedAt != nil, peerHello: report.peerFrameAt != nil,
                unrosteredLeaf: report.unrosteredLeaf == true, ending: ending, key: key,
                frameAfterHeader: report.frameAfterHeader == true)
            let type = injected ? "injected" : "observed"
            switch outcome {
            case .awaiting: emit(check, .notRunEnvironment, "awaiting corroboration", type, key)
            case .open: emit(check, .notRunEnvironment, "inconclusive", type, key)
            case .pass: emit(check, .pass, "negative peer verdict", type, key)
            case .fail: emit(check, .fail, "prohibited continuation", type, key)
            }
        }
        guard kind == "terminal", report.authenticated else { return output }
        if report.peerDeviceID != nil { emit(.peerIdentification, .pass, "authenticated peer") }
        emit(.exporterBoundHello, .pass, "exporter-bound signatures verified")
        if let timing = report.timing, timing.ending != .refusedHeader && timing.ending != .interrupted {
            emit(
                .framesTimed, timing.frames == ProofTimedExchange.frameCount ? .pass : .fail,
                "\(timing.frames) timed frames")
            if timing.fullBudgetFrameRoundTripNanoseconds.value != nil {
                emit(.framesWithinBudget, .pass, "full-budget round trip")
            }
        }
        if let echo = report.echo, echo.ending == .completed || echo.ending == .interrupted {
            let status = ProofEchoOutcome.status(
                count: echo.framesEchoed, endedBy: echo.endedBy, roleConflict: ProofSessionRefusal.roleConflict.code)
            emit(
                .framesTimed, status,
                status == .notRunEnvironment
                    ? "interrupted: \(echo.endedBy)" : "\(echo.framesEchoed) echoes, \(echo.endedBy)")
            if echo.budgetEchoed { emit(.framesWithinBudget, .pass, "full-budget echo") }
        }
        if let matched = report.rejoinSecretMatched {
            emit(.rejoinWithoutSecret, matched ? .pass : .fail, "discovery secret match \(matched)")
        }
        return output
    }

    static func healthy(_ report: ProofSessionReport) -> Bool {
        guard report.authenticated, !report.closedByDeduplication, report.appliedFault == "none",
            report.ending == ProofSessionEnding.Exchange.completed.rawValue, report.peerDeviceID != nil,
            report.sessionCode != nil, report.connectionID != nil
        else { return false }
        if let timing = report.timing {
            return timing.frames == 100 && timing.clockSamples.count == 20
                && timing.fullBudgetFrameRoundTripNanoseconds.value != nil
        }
        guard let echo = report.echo else { return false }
        return echo.endedBy == "done" && echo.framesEchoed == 100 && echo.clockReplies == 20 && echo.budgetEchoed
    }
}
