# R2m-fix1-amendment1

## 1. Identification

- Project — Lisa
- Parent plan — `R2m-fix1`, Revision 17
- Amendment number — 1
- Date — 2026-12-15
- Scope — R2 M1, X1 owner verification harness
- Affected decision — D-78
- Affected implementation requirement — Section 7, Step 37
- Related open judgment — A-3
- Related verification fixture — B5
- Classification — Specification defect identified through owner verification
- Status — Owner-authorized amendment for implementation

## 2. Background and owner observation

During X1 Attempt 3, Try 1, the owner executed the prescribed macOS Build For Testing workflow and subsequently invoked:

```sh
swift run lisa-verify attach-build "$RUN" $CASE \
    --log "$TRY/$D/build.txt" \
    --derived-data "$TRY/$D/dd"
```

The harness returned:

```text
Build checkpoint consumed. log-paths, destination unproven, other.
Error: wrong or ambiguous build identity
```

Independent inspection of the owner's preserved build evidence established the following observations.

1. Xcode reported a successful build.
2. The exported build log contained zero compiler errors.
3. The build identity script executed once.
4. The exported log contained two byte-identical `LISA_PROOF_BUILD_IDENTITY` records, at lines 3103 and 3105, separated by an empty line.
5. Both records contained the same valid build-action UUID, commit, platform, SDK, model and device digest fields.
6. The recorded commit matched the requested commit.
7. The platform was `macosx`, and the SDK was `macosx27.2`.
8. Both identity records matched the generated `LisaProofBuildIdentity.plist` in all six fields.
9. The model and device digest fields were present and empty, as permitted for the Mac.
10. The preserved log's SHA-256 matched the harness's recorded evidence digest.

These observations establish a repeated representation of the same build identity in the exported log.

They do not establish completion of E-2, successful preflight, installation qualification, runtime verification, or any subsequent owner verification requirement.

## 3. Root cause

Revision 17, Section 7, Step 37, requires exactly one identity line as part of the success evidence.

The implementation in `Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift` enforces that requirement through the condition:

```swift
identities.count == 1
```

The implementation conforms to the original requirement.

The original requirement incorrectly assumes that the number of occurrences of an identity record in an exported Xcode log necessarily equals the number of distinct build identities represented by that log.

The observed Xcode All Messages export disproves that assumption for the owner's environment.

## 4. Normative amendment

### 4.1 Replacement of the affected Step 37 requirement

Within the success-evidence requirements of Step 37, replace the requirement for exactly one identity line with the following requirement for Xcode window exports:

> A successful Xcode window build must provide exactly one distinct, valid build identity attributable to the intended build action. Multiple byte-identical occurrences of that identity may be accepted as repeated representations of the same identity, provided that every applicable identity validation, build attribution, destination validation, product comparison and independent evidence requirement succeeds.

All other success-evidence requirements remain in force.

The existing identity-record cardinality requirements for `xcodebuild` and `x1-cli` logs remain unchanged. This amendment addresses the observed Xcode window export behavior.

### 4.2 Identity equivalence

For the purpose of this amendment, two identity records qualify as repeated representations only when their complete identity-line payloads are byte-identical, excluding the line terminator.

The comparison must preserve the complete emitted identity record, including:

- Build-action UUID
- Commit
- Platform
- SDK
- Model
- Device SHA-256
- Field names, ordering and values
- Explicitly present empty fields
- Any additional emitted content

Do not establish equivalence through UUID equality alone, partial-field equality, parsed dictionary equality, case folding, whitespace normalization, escape replacement, field sorting, or omission of unrecognized content.

Do not modify the original evidence bytes or the evidence digest to perform this comparison.

The implementation may use an equivalent lossless representation that preserves these semantics.

### 4.3 Validation and refusal

The evaluator must inspect all identity-record occurrences.

Repeated identical representations may satisfy the identity cardinality requirement only when they represent one valid identity and no independent evidence indicates multiple build actions, mixed logs, or conflicting provenance.

The evaluator must continue to refuse successful-build acceptance when any of the following applies:

1. No required identity record exists.
2. More than one distinct identity record exists.
3. Identity records contain different build-action UUIDs.
4. Identity records share an action UUID but disagree on any other field.
5. An identity record is malformed, incomplete or contradictory.
6. An identity record contains duplicated field keys.
7. A required field is absent.
8. The commit, platform, SDK, supplied device evidence or other required identity values fail the applicable validation.
9. The identity disagrees with the actual product identity.
10. Independent evidence establishes multiple build actions or conflicting build provenance.
11. Any other applicable Revision 17 acceptance requirement fails.

A valid record must never conceal an invalid or contradictory record.

Selection of the first record, last record, majority record, or whichever record matches the expected result is prohibited.

Identical malformed records remain invalid.

### 4.4 Preservation of existing evidence requirements

This amendment changes only the interpretation of repeated identical identity records in Xcode window exports.

All existing requirements remain in force, including:

- Worktree, run and commit binding
- Build checkpoint admission and consumption
- One build per device per run
- Evidence ownership and attribution
- Destination verification
- Independent classification of build failures
- Successful build completion evidence
- Compilation and link evidence
- CodeSign path verification
- Product uniqueness
- Embedded identity verification
- Product fingerprinting
- Test-plan resolution
- Strict preflight
- Installation qualification
- Runtime self-check
- Evidence integrity and privacy
- Redacted return validation

Missing optional device values retain their existing treatment under D-78.

An empty permitted value and an absent required key remain distinguishable.

The existing treatment of failed builds without an identity record remains unchanged.

No build may receive additional qualification or verification credit solely because its repeated identity records are equivalent.

### 4.5 Diagnostic requirements

Improve the affected diagnostic path so that an owner can distinguish, where determinable:

- Missing build identity
- Malformed build identity
- Conflicting build identities
- Build identity disagreement with the expected run or target
- Repeated identical identity records accepted under this amendment

Where appropriate, record the number of observed identity occurrences and the number of distinct identity records.

Preserve the independence of attribution, destination, outcome and failure classification.

A refusal occurring during identity evaluation must not manufacture a destination conflict or a compilation failure.

Diagnostic improvements must preserve existing machine-readable contracts and privacy requirements. Do not expose raw device identifiers, signing information, private paths, owner evidence or unnecessary identity values through redacted output.

### 4.6 A-3 disposition

Record the owner's observation as evidence that the previous single-occurrence assumption does not hold for the observed Xcode All Messages export.

The observation supports correction of the evaluator as anticipated by A-3.

The corrected implementation still requires owner verification against an actual Xcode window build. Synthetic regression success alone cannot establish the corrected Apple-platform behavior.

Preserve the historical observation and distinguish it from subsequent validation of the amended evaluator.

## 5. Mandatory regression coverage

Extend the applicable verification coverage using synthetic, privacy-preserving fixtures.

Retain the original representative B5 fixture and introduce additional cases representing the newly observed export behavior. Do not replace the original coverage.

At minimum, exercise the following cases.

| ID     | Scenario                                                                                       | Required result                                                    |
| ------ | ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| AM1-01 | One valid identity record in a complete successful window build                                | Eligible for normal subsequent validation                          |
| AM1-02 | Two byte-identical valid records separated by an empty line, reproducing the owner observation | Same eligibility as AM1-01                                         |
| AM1-03 | More than two byte-identical valid representations of one action                               | Same eligibility as AM1-01                                         |
| AM1-04 | Different action UUIDs                                                                         | Refused                                                            |
| AM1-05 | Same UUID with a different commit                                                              | Refused                                                            |
| AM1-06 | Same UUID with different platform, SDK, model or device digest                                 | Refused for each mutation                                          |
| AM1-07 | One valid record and one malformed record, in either order                                     | Refused                                                            |
| AM1-08 | Repeated identical malformed records                                                           | Refused                                                            |
| AM1-09 | Missing identity on an otherwise successful build                                              | Refused                                                            |
| AM1-10 | Duplicated identity field keys or missing required keys                                        | Refused                                                            |
| AM1-11 | Valid repeated Mac identities with explicitly empty permitted device fields                    | Eligible for normal subsequent validation                          |
| AM1-12 | Repeated identity records that disagree with the product plist                                 | Refused                                                            |
| AM1-13 | Repeated identities with incorrect attribution or destination evidence                         | Existing refusal or blocking rules apply                           |
| AM1-14 | Repeated identities in an incomplete or unsuccessful build                                     | No false success                                                   |
| AM1-15 | Failed build without an identity record                                                        | Existing failure classification remains intact                     |
| AM1-16 | Multiple records that become equal only after lossy normalization                              | Refused                                                            |
| AM1-17 | Identical records accompanied by independent evidence of distinct build actions                | Refused                                                            |
| AM1-18 | Existing CLI and receipted build paths                                                         | Original acceptance and refusal semantics preserved                |
| AM1-19 | Attachment refusal after checkpoint admission                                                  | Checkpoint remains consumed                                        |
| AM1-20 | Successful attachment with repeated identical records                                          | Exactly one accepted build record, subject to every remaining gate |
| AM1-21 | Diagnostic and redacted export paths                                                           | Correct classification without privacy regression                  |

Exercise both the evaluator and the actual attachment integration path where applicable.

For AM1-02, demonstrate that the original implementation rejects the representative fixture and that the corrected implementation processes it successfully through all applicable synthetic attachment checks.

Include the complete successful build evidence required by Revision 17 in positive integration fixtures. Do not achieve a passing result by bypassing the evaluator, injecting a final verdict, omitting downstream validation or weakening an existing assertion.

## 6. Historical evidence and recovery

The original Attempt 3 Try 1 remains a historical refused attachment.

Its build log, checkpoint, event history, DerivedData, product, worktree and other evidence must remain unmodified.

This amendment grants no authority to:

- Rewrite the historical attachment result
- Restore or manufacture an unused checkpoint
- Edit or deduplicate the owner's exported build log
- Reattach the original build to obtain acceptance
- Transfer its product or evidence into a new try
- Assign retroactive verification credit

Following implementation and verification of this amendment, the owner must use a fresh try under the amended revision using the existing X1 recovery procedure.

All destinations must satisfy the applicable requirements within the same new run.

## 7. Acceptance criteria

The amendment is technically implemented when:

1. The original defect is reproduced using an appropriate synthetic fixture.
2. The amended evaluator correctly distinguishes repeated identical records from conflicting identities.
3. All mandatory regression cases have been implemented and executed, or any genuinely unavailable execution has been explicitly identified as outstanding.
4. Existing relevant verification coverage remains passing.
5. No unrelated evidence requirement, privacy boundary or qualification gate has been weakened.
6. The amendment and corresponding implementation and verification records are stored under the project's established conventions.
7. The remaining Apple-platform verification requirements are explicitly communicated to the owner.

Implementation acceptance and actual owner verification remain separate decisions.

## 8. Unaffected scope

All provisions of Revision 17 outside the explicit changes in this amendment remain in force.

This amendment does not authorize changes to Lisa's product behavior, general R2 development, subsequent milestones, the pending Design A policy decisions, or the adoption of any unverified Apple-platform assumption.
