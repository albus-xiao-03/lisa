// The witness of outbound submissions (R2 plan §6): before an attempt is marked submitting, and so before any byte of
// it can leave the host, a witness records durably that it is about to be made, apart from the database that a restore
// could rewind. A restore then knows which deliveries an earlier run may have sent, and never sends them again blindly
// (R2-D12). Lisa Core witnesses in its evidence journal; R1 has no witness.

import Foundation

/// One delivery attempt about to be submitted, as a witness records it: identifiers, never content.
public struct WitnessedSubmission: Hashable, Sendable {
    /// The delivery's identifier.
    public let delivery: String
    /// The delivery's payload key, such as `reminder:<id>`.
    public let payloadKey: String
    /// The delivery's channel.
    public let channel: String
    /// The attempt's number, from 1.
    public let attempt: Int

    public init(delivery: String, payloadKey: String, channel: String, attempt: Int) {
        self.delivery = delivery
        self.payloadKey = payloadKey
        self.channel = channel
        self.attempt = attempt
    }
}

/// Records a submission durably before it is made.
public protocol SubmissionWitness: Sendable {
    /// Returns once `submission` is recorded durably. Throws when it cannot be: the submission must then not be made.
    func witness(_ submission: WitnessedSubmission) async throws
}
