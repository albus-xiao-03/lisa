import Foundation

/// Only the local issuance journal determines supersession. Imported device clocks never order attempts.
public enum VerifyAttempt {
    public static func issue(
        _ run: VerifyRun, store: VerifyRunStore, scope: String, device: String, peer: String? = nil
    ) throws -> String {
        func binding(_ name: String) throws -> [String: String] {
            let q = try X1InstallationQualification(run, store: store, device: name)
            guard q.verdict == "PASS", let current = q.current, let marker = q.marker, let build = q.build else {
                throw VerifyError.store("first qualify \(name)")
            }
            return [
                "installation": current, "marker": marker, "buildAction": build["buildAction"],
                "fingerprint": build["fingerprint"],
            ]
        }
        let journal = try store.events(run).filter { $0.kind == "attempt" }
        guard
            journal.enumerated().allSatisfy({
                $0.element["sequence"] == String($0.offset + 1) && $0.element["run"] == run.id.text
            })
        else { throw VerifyError.store("invalid issuance journal") }
        var fields = try binding(device)
        if let peer {
            guard scope == "cleanup-b", peer != device else {
                throw VerifyError.invalidInput("cleanup needs a distinct witness")
            }
            fields["peer"] = peer
            for (key, value) in try binding(peer) { fields["peer." + key] = value }
        } else {
            guard
                ["permission.prompt", "permission.denial"].contains(scope)
                    || scope.hasPrefix("OV-APPLE-X1-FETCH-") && run.selection.contains(where: { $0.text == scope })
            else { throw VerifyError.invalidInput("use a selected FETCH case, permission or cleanup-b with --peer") }
        }
        let token = UUID().uuidString
        fields["sequence"] = String(journal.count + 1)
        fields["token"] = token
        fields["scope"] = scope
        fields["run"] = run.id.text
        try store.append(X1Event("attempt", device: device, fields), to: run)
        return token
    }
}
