// PROOF ONLY — Small portable evidence surface. The app additionally stores original reports.
protocol ProofEvidenceItem {
    var runID: String { get }
    var caseID: String { get }
    var design: String? { get }
    var check: String { get }
    var status: ProofStatus { get }
    var observed: String { get }
    var monotonicNanoseconds: UInt64 { get }
    var details: [String: String] { get }
    var eventID: String? { get }
    var origin: ProofEvidenceOrigin? { get }
    var roundCondition: ProofRoundCondition? { get }
}
