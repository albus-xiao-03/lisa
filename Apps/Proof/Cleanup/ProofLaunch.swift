// Exactly one startup path. Both factories are lazy, including when container exclusion fails.
enum ProofLaunch<Normal, Cleanup> {
    case blocked
    case verification(Normal)
    case cleanup(Cleanup)

    init(arguments: [String], exclusive: Bool, normal: () -> Normal, discard: () -> Cleanup?) {
        if !exclusive {
            self = .blocked
        } else if arguments.contains("--lisa-proof-cleanup") {
            if let value = discard() { self = .cleanup(value) } else { self = .blocked }
        } else {
            self = .verification(normal())
        }
    }
}
