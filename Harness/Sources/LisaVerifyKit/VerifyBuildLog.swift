// Three independent findings. Unsuccessful attribution cannot become product evidence.
import Foundation

public enum VerifyBuildLog {
    public static func evaluate(
        _ data: Data, path: String, dd: String, run: VerifyRun,
        target: X1LaunchTarget, device: String?, exit: Int?, events: [X1Event]
    ) -> [String: String] {
        let hash = VerifyAppleEvidence.digest(data)
        let expected = device.map(VerifyAppleEvidence.deviceHash) ?? ""
        var result = [
            "logPath": path, "logSHA256": hash, "dd": dd, "deviceSHA256": expected,
            "attribution": "unresolved", "destination": "unproven", "class": "other", "case": target.caseID,
        ]
        func finish(_ status: String, _ reason: String) -> [String: String] {
            result["status"] = status
            result["reason"] = reason
            return result
        }
        let cli = events.filter { $0.kind == "receipt" }
        if cli.last(where: { $0.device == target.rawValue })?["state"] == "opened" {
            return finish("refused", "its x1-cli build never finished. Start the next try")
        }
        let receipt = cli.last(where: { $0["logPath"] == path })
        if let receipt {
            guard receipt["state"] == "finalized", receipt["logSHA256"] == hash,
                let open = cli.first(where: { $0.id == receipt["opened"] && $0["state"] == "opened" }),
                ["run", "case", "dd", "logPath", "deviceSHA256", "destination"].allSatisfy({ open[$0] == receipt[$0] }),
                open.device == receipt.device, receipt.device == target.rawValue, receipt["run"] == run.id.text,
                receipt["case"] == target.caseID, receipt["dd"] == dd, receipt["exitStatus"] == exit.map(String.init)
            else { return finish("refused", "tampered or inconsistent receipt") }
            result["attribution"] = "x1-cli"
            result["receipt"] = receipt.id
            guard expected == receipt["deviceSHA256"],
                receipt["destination"] == (device.map { "id=" + $0 } ?? "platform=macOS")
            else { return finish("refused", "conflicting destination evidence") }
        }
        guard let root = run.x1?.worktree, let text = String(data: data, encoding: .utf8) else {
            return finish("refused", "unreadable log")
        }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let last = lines.last(where: { !$0.isEmpty }) ?? ""
        result["exitStatus"] = exit.map(String.init)
        result["finalLine"] = last
        var compiling = false
        var own = false
        var linked = false
        var linking = false
        var compileFailure = false
        var errorSeen = false
        var buildPath = false
        var source = false
        var mac = false
        var errors: [String] = []
        var errorCount = 0
        var linkFailure = false
        var signed = Set<String>()
        var invocations: [String] = []
        var identities: [String] = []
        let tasks = ["SwiftCompile", "CompileC", "Ld", "SwiftDriver"]
        let triple = target == .mac ? #"(arm64|x86_64)-apple-macos[x0-9.]*($|\s)"# : #"arm64-apple-ios[0-9.]*($|\s)"#
        func normalized(_ line: String) -> String {
            line.replacingOccurrences(of: "\\ ", with: " ").replacingOccurrences(of: "\\'", with: "'")
        }
        for (i, raw) in lines.enumerated() {
            let line = normalized(raw)
            if line.hasPrefix("LISA_PROOF_BUILD_IDENTITY ") { identities.append(line) }
            if line == "Command line invocation:" {
                invocations.append(lines.dropFirst(i + 1).first(where: { !$0.isEmpty }) ?? "")
            }
            let task = String(line.prefix(while: { !$0.isWhitespace }))
            if tasks.contains(task) {
                compiling = !line.contains("target 'LisaOwnerUITests")
                linking = task == "Ld" && line.contains("/LisaProof.app/") && line.contains("target 'LisaProof'")
                if task == "SwiftCompile" && line.contains("target 'LisaProof'") { own = true }
            } else if [
                "CodeSign", "ProcessProductPackaging", "PhaseScriptExecution", "Copy", "Resolve", "SwiftEmitModule",
            ].contains(task)
                || (line.contains("(in target '") && !line.contains("error:"))
            {
                compiling = false
            }
            if line.contains("error:") {
                errorSeen = true
                errorCount += 1
                linkFailure = linkFailure || compiling && linking
                compileFailure = compileFailure || compiling
                if let range = line.range(of: root + "/"), errors.count < 5 {
                    let location = line[range.upperBound...].split(separator: ":")
                    if location.count > 1, let number = Int(location[1]), !location[0].contains("..") {
                        errors.append("\(location[0]):\(number)")
                    }
                }
            }
            if task == "CodeSign", let end = line.range(of: "/LisaProof.app"),
                !line[end.upperBound...].hasPrefix("/")
            {
                let path = String(line.dropFirst(9).prefix(upTo: end.upperBound)).trimmingCharacters(
                    in: CharacterSet(charactersIn: "\"' "))
                signed.insert(path)
            }
            if !line.contains("error:") && !line.contains("/../") {
                if compiling && line.contains(root + "/")
                    && [".swift", ".c ", ".m "].contains(where: { line.contains($0) })
                {
                    source = true
                }
                if line.contains(dd + "/") && (line.contains("/Build/") || task == "CodeSign") { buildPath = true }
                if compiling && linking && line.range(of: triple, options: .regularExpression) != nil,
                    line.contains("-target "), line.contains("/LisaProof")
                {
                    linked = true
                }
                if line.contains("MacOSX") || line.contains("-apple-macos") || line.contains("macosx") { mac = true }
            }
        }
        if receipt == nil && buildPath && source { result["attribution"] = "log-paths" }
        result["errorCount"] = String(errorCount)
        result["failureClass"] = linkFailure ? "link" : compileFailure ? "compile" : "other"
        result["errors"] = errors.joined(separator: "\n")
        result["class"] = compileFailure ? "compile-link" : "other"
        result["identityPresent"] = String(!identities.isEmpty)
        result["invocationPresent"] = String(!invocations.isEmpty)
        result["identityComparison"] = "unavailable"
        result["invocationComparison"] = "unavailable"
        func conflict(_ field: String) -> [String: String] {
            result[field] = "conflict"
            return finish("refused", "conflicting destination evidence")
        }
        var identity = [String: String]()
        if let line = identities.first {
            for field in line.split(separator: " ").dropFirst() {
                let pair = field.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2, identity[String(pair[0])] == nil else { return conflict("identityComparison") }
                identity[String(pair[0])] = String(pair[1])
            }
            guard identities.count == 1, identity["commit"] == run.commit, identity["platform"] == target.platform,
                identity["sdk"]?.hasPrefix(target.platform) == true,
                UUID(uuidString: identity["action"] ?? "") != nil,
                let model = identity["model"], let digest = identity["device-sha256"]
            else {
                return finish("refused", "wrong or ambiguous build identity")
            }
            result["modelPresent"] = String(!model.isEmpty)
            result["digestPresent"] = String(!digest.isEmpty)
            result["identityDeviceSHA256"] = digest
            result["model"] = model
            result["buildAction"] = identity["action"]
            result["platform"] = identity["platform"]
            result["sdk"] = identity["sdk"]
            let macModel = target == .mac && (model.contains("Mac") || ["arm64", "x86_64"].contains(model))
            guard model.isEmpty || model.hasPrefix(target.family) || macModel,
                digest.isEmpty
                    || (digest.count == 64 && digest.allSatisfy(\.isHexDigit) && (target == .mac || digest == expected))
            else { return conflict("identityComparison") }
            if target != .mac && !digest.isEmpty { result["identityComparison"] = "agreement" }
            mac = mac || target == .mac
        }
        let hasID = result["identityComparison"] == "agreement"
        if let invocation = invocations.first {
            let parts = invocation.components(separatedBy: " -destination ")
            guard invocations.count == 1, invocation.contains("xcodebuild"), parts.count <= 2 else {
                return conflict("invocationComparison")
            }
            if parts.count == 2 {
                let value = parts[1].components(separatedBy: " -")[0].trimmingCharacters(
                    in: CharacterSet(charactersIn: " \"'"))
                let claims = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                let ids = claims.filter { $0.hasPrefix("id=") }
                let platforms = claims.filter { $0.hasPrefix("platform=") }
                guard ids.count <= 1, platforms.count <= 1,
                    platforms.isEmpty || platforms.first == (target == .mac ? "platform=macOS" : "platform=iOS"),
                    target == .mac ? ids.isEmpty && !platforms.isEmpty : ids.first == "id=" + (device ?? "")
                else {
                    return conflict("invocationComparison")
                }
                result["invocationComparison"] = "agreement"
            }
        }
        let invocationID = result["invocationComparison"] == "agreement"
        result["invocationDestinationPresent"] = String(invocationID)
        if receipt != nil {
            result["destinationSource"] = "receipt"
        } else if hasID {
            result["destinationSource"] = "identity"
        } else if invocationID && target != .mac {
            result["destinationSource"] = "invocation"
        } else if target == .mac && mac && buildPath {
            result["destinationSource"] = "mac-folder"
        }
        if result["destinationSource"] != nil { result["destination"] = "proven" }

        let failed =
            (exit != nil && exit != 0) || lines.contains(where: { $0.hasPrefix("** ") && $0.hasSuffix(" FAILED **") })
            || last.hasPrefix("Build failed")
        let window = exit == nil && lines.count > 1 && lines[1] == "Showing All Messages"
        let success = window ? last.hasPrefix("Build succeeded") : exit == 0 && last == "** TEST BUILD SUCCEEDED **"
        result["outcome"] = failed ? "failed" : success ? "success" : "incomplete"
        if result["attribution"] == "unresolved" {
            return finish(
                failed ? "failed" : "refused", failed ? "an unattributed failed build" : "build paths unresolved")
        }
        if result["destination"] != "proven" {
            return finish(
                "blocked", "this window build names no device. Start a new try and use x1-cli for this device")
        }
        if failed { return finish("failed", compileFailure ? "compile or link failure" : "failure outside compiling") }
        guard !identities.isEmpty else { return finish("refused", "no build identity") }
        guard success, !errorSeen, own, linked, signed.count == 1 || (signed.isEmpty && receipt != nil) else {
            return finish("refused", "incomplete build evidence")
        }
        result["codeSign"] = signed.first
        result["class"] = "success"
        return finish("candidate", "product and test plan required")
    }
}
