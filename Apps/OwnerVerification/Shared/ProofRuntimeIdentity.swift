// Proof smoke only. Resolve the launched app's evidence without knowing the expected build.
enum ProofRuntimeIdentity {
    enum Failure: String, Error {
        case unavailable = "the build identity element has no usable text"
        case malformed = "the build identity is incomplete or malformed"
        case conflict = "the build identity accessibility representations conflict"
    }

    static func resolve(label: String, value: String?) throws(Failure) -> String {
        let texts = [label, value ?? ""].filter { !$0.isEmpty }
        guard !texts.isEmpty else { throw .unavailable }
        for text in texts {
            guard let caption = matchingCaption(for: text) else { continue }
            // Both full payloads and the optional visible caption must agree, including case.
            guard texts.allSatisfy({ $0.utf8.elementsEqual(text.utf8) || $0.utf8.elementsEqual(caption.utf8) }) else {
                throw .conflict
            }
            return text
        }
        throw .malformed
    }

    private static func matchingCaption(for text: String) -> String? {
        let parts = text.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, text.utf8.allSatisfy({ $0 < 128 }),
            parts[0].wholeMatch(of: /[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}/) != nil,
            parts[1].wholeMatch(of: /[0-9A-Fa-f]{40}/) != nil,
            parts[2].wholeMatch(of: /[0-9A-Fa-f]{64}/) != nil
        else { return nil }
        // ResultsView displays the first twelve characters of each component.
        return "Action \(parts[0].prefix(12)) · commit \(parts[1].prefix(12)) · fingerprint \(parts[2].prefix(12))"
    }
}
