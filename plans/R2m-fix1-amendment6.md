# R2m-fix1-amendment6

## X1 comprehensive owner-test cleanup and persistent test-data lifecycle management

| Property | Value |
|---|---|
| Project | Lisa |
| Parent plan | R2m-fix1, Revision 17 |
| Preceding amendments | R2m-fix1-amendment1 through amendment5 |
| Amendment number | 6 |
| Date | 2026-12-18 |
| Authorization | Owner-authorized |
| Scope | R2 M1, X1 owner verification harness |
| Origin | Attempt 3, Try 16, physical iPhone owner verification following deletion and reinstallation of the proof application |
| Observed revision | 1a143ce2e4eedc87c6072315b0ec584e96f84449 |
| Primary affected requirements | R2 §10.8, D-54, D-78 and D-79 |
| Related assumption | A-27 |
| Classification | Harness lifecycle specification deficiency, cleanup implementation deficiency and incorrect platform assumption |
| General development | Paused |
| Owner verification | Pending |
| Actual owner cleanup | Reserved for explicit owner execution |

## 1. Purpose

Provide a permanent, comprehensive, independently verifiable
cleanup capability within the Lisa owner verification harness.

The owner shall be able to remove all identifiable and
accessible test-generated data across every participating
device, including persistent data associated with earlier
verification attempts, obsolete installations, deleted
applications, abandoned runs and incomplete execution.

Cleanup shall remain available when normal verification
operations are blocked by enrollment, recovery, installation
or evidence integrity errors.

The capability shall support a genuinely fresh owner-test
environment without requiring the owner to erase an entire
device, reset an entire Keychain, modify production
credentials or manually construct a separate cleanup
application.

The harness shall explicitly identify anything it cannot
safely remove or independently verify.

This amendment grants no owner verification credit.

## 2. Relationship to existing governing requirements

R2m-fix1 Revision 17 and Amendments 1–5 remain authoritative
except for the explicit lifecycle changes introduced below.

The existing requirements concerning evidence preservation,
immutable action records, historical result integrity and
failure precedence remain effective throughout ordinary
verification.

This amendment introduces a distinct owner-authorized
decommissioning operation.

An explicitly confirmed comprehensive cleanup may permanently
discard the selected owner-test environment, including its
historical evidence.

This is a narrow exception to the preservation requirements
of the parent plan and preceding amendments, including
Amendment 5 Section 15.

The exception applies exclusively to the implemented,
owner-controlled cleanup operation.

It does not authorize a development agent to delete actual
owner evidence, alter historical results, conceal verification
failures or obtain a different result in an existing run.

The governing development restrictions on temporary files,
development artifacts and repository operations remain in
force.

## 3. Observed owner execution failure

### 3.1 Execution context

The owner completed earlier owner-test attempts and
subsequently deleted the LisaProof application from the
physical iPhone before reinstalling it during a later
verification attempt.

During Attempt 3, Try 16, the physical iPhone application
reported the following build identity.

| Field | Observed value |
|---|---|
| Build action prefix | D24BDC98-2AB |
| Commit prefix | 1a143ce2e4ee |
| Product fingerprint prefix | 164ad93ccea5 |

The following outcomes were independently established from
the owner-test records.

- The build was accepted.
- Strict preflight succeeded.
- The UI smoke execution passed, pending qualification.
- The installed application matched the accepted product.
- The application refused further installation qualification.

The Results screen displayed:

> Stop — unresolved recovery or evidence error

The Xcode execution diagnostics contained:

> Recovery or enrollment could not be verified. Stop and export diagnostics. foreign

Installation-token input and the portable-module self-check
were disabled.

### 3.2 Relevant implementation behavior

The existing proof application stores related state across
multiple independent persistence mechanisms.

These include:

- Data-protection Keychain items.
- Secure Enclave-backed permanent keys.
- Keychain certificates.
- Application preferences.
- Application Support recovery files.
- Per-run Documents directories.
- Host-side verification records.

The application initializes its recovery and enrollment
model during startup.

The recovery model may enter an integrity-error state when
persistent identity material cannot be reconciled with
application-local records.

The existing implementation appropriately refuses to silently
replace an unverified identity.

However, the owner lacks a complete independent mechanism
for intentionally discarding the entire proof environment.

### 3.3 Incorrect cleanup assumption

The existing Harness/docs/CLEANUP.md states that deleting
the application removes its Keychain items and keys on
iPhone and iPad.

That assumption is invalid as a guaranteed lifecycle
property.

Apple's platform behavior permits Keychain items to survive
application deletion and become accessible to an appropriately
entitled subsequent installation.

The implementation shall tolerate both persistence and
absence of such items.

Reference:

https://developer.apple.com/forums/thread/36442

https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps

https://developer.apple.com/documentation/security/updating-and-deleting-keychain-items

### 3.4 Defect classification

The following deficiencies are established.

1. The existing cleanup procedure does not cover all
   persistent owner-test resources.

2. The documented mobile Keychain deletion guarantee is
   incorrect.

3. The existing recovery mechanism can prevent access to
   operations needed to dispose of inconsistent test state.

4. The harness lacks historical orphan discovery independent
   of surviving installation records.

5. The harness lacks comprehensive cross-device cleanup
   verification.

The observed failure is consistent with persistent proof
material surviving deletion of application-local state.

The precise Keychain item or recovery branch responsible for
the observed Try 16 failure has not been conclusively
identified.

Do not manufacture a more specific historical diagnosis.

## 4. Cleanup scope

### 4.1 Supported destinations

The comprehensive cleanup capability shall cover:

- The physical Mac.
- The physical iPhone.
- The physical iPad.
- Every identifiable Apple simulator used for LisaProof.
- The host-side owner verification harness.
- Historical owner-test workspaces and generated artifacts.

The design shall accommodate multiple installations and
historical destinations.

A missing device shall remain explicitly unresolved until
its cleanup is completed or its absence is separately
accounted for.

### 4.2 Historical coverage

Cleanup shall cover identifiable test-generated resources
regardless of whether:

- The original test application remains installed.
- The original application was deleted.
- The application was reinstalled.
- The original application bundle remains available.
- The original run directory survives.
- The original installation token survives.
- The original enrollment preferences survive.
- The original recovery file survives.
- The original Git worktree survives.
- The original verification attempt completed.
- The original verification attempt passed or failed.
- A previous cleanup operation was interrupted.

Historical cleanup shall not depend exclusively on a current
run ID, surviving resource manifest or successfully restored
proof identity.

### 4.3 Definition of comprehensive cleanup

Comprehensive cleanup means removal of all safely attributable
and accessible resources generated by the owner-test harness
within the selected scope.

Resources outside the application's authority shall be
individually identified and assigned an appropriate residual
status.

The harness shall never represent incomplete or unverifiable
cleanup as complete.

## 5. Permanent owner-facing interface

### 5.1 Existing functionality

Preserve the existing single-run interface.

```sh
swift run lisa-verify cleanup <run-id>
```

Preserve its existing scope and applicable confirmation
semantics.

A single-run cleanup shall not implicitly delete global
device identities or resources belonging to other runs.

### 5.2 Comprehensive cleanup

Provide a permanent comprehensive cleanup interface.

The following is the required minimum command surface.

```sh
swift run lisa-verify cleanup --all
```

This command shall perform non-destructive discovery,
inventory and planning.

```sh
swift run lisa-verify cleanup --all --apply
```

This command shall initiate the owner-confirmed cleanup
workflow.

Equivalent supplementary commands or options may be added
where they improve individual device handling, resumption,
verification or automation.

The comprehensive operation shall never be activated
implicitly by a normal verification command.

The existing single-run --yes option shall not silently
authorize comprehensive deletion.

### 5.3 Integrated application capability

The existing LisaProof application shall contain a permanent
cleanup capability available on every supported Apple
destination.

The owner shall not need to maintain a separate project,
temporary cleanup application or independently authored
deletion script.

A dedicated launch mode or shared cleanup scheme using the
existing LisaProof target is permitted.

The normal application interface shall provide a discoverable
path to the cleanup procedure, including an explanation of
any required relaunch.

Cleanup shall be available when normal Results controls
are disabled.

### 5.4 Deleted applications

When an original proof application has already been deleted,
the owner shall be able to install the cleanup-capable
LisaProof build under the appropriate signing identity and
access group.

The subsequent installation shall be capable of discovering
and removing surviving proof-owned items without requiring
the deleted application's original recovery metadata.

Do not require a separate cleanup binary with an unrelated
bundle identifier.

## 6. Independent cleanup startup

Cleanup mode shall be selected before normal proof-model
initialization and before any operation capable of creating
or restoring test resources.

Entering cleanup mode shall not require:

- A valid run.
- A valid installation token.
- A valid enrollment.
- An existing roster.
- A readable recovery journal.
- A successful E-2 result.
- A valid previous certificate.
- A successful identity reconciliation.
- A functioning Nearby session.
- A reachable Lisa Core.

The cleanup path shall not:

- Generate a new device identity.
- Generate a new signing or agreement key.
- Provision Design B.
- Establish a new proof roster.
- Generate discovery secrets.
- Create a verification run.
- Create an installation qualification.
- Resume a previous verification exercise.
- Restore or recreate discarded evidence.
- Initiate Nearby communication.
- Contact external providers.

A normal startup integrity error shall not prevent cleanup.

The application shall remain in a cleanup-safe state until
the owner explicitly exits that mode or intentionally begins
a new ordinary verification lifecycle.

A verification relaunch in cleanup mode shall not recreate
the resources just removed.

## 7. Keychain and cryptographic resource cleanup

### 7.1 Ownership discovery

Independently inspect the current implementation and
applicable reachable repository history to establish the
complete inventory of proof-owned Keychain resources.

Review at least:

- ProofKeychain
- ProofDeviceKeys
- ProofRosterStore
- ProofSetupText
- SecureEnclaveTLSKey
- ProofIdentityProvisioner
- ProofTrialRecovery
- ProofModel
- Proof application entitlements and signing configuration

The original proof service is:

```text
org.example.lisa.proof
```

The identified proof Keychain access group is:

```text
$(AppIdentifierPrefix)org.example.lisa.proof
```

Review historical bundle identifiers, including:

```text
org.example.lisa.proof
dev.albusxiao.lisa.proof
```

A historical bundle identifier alone shall not be treated
as sufficient proof of Keychain access or ownership.

Use the actual authorized access group and signing prefix.

### 7.2 Generic-password items

Remove every safely identified proof-owned generic-password
item, including the known accounts:

```text
device-id
operation-key-se
operation-key-sw
agreement-key
proof-setup-text
```

Cover historical supported variants and incomplete identity
sets.

Deleting the generic-password items alone shall not be
reported as complete Keychain cleanup.

### 7.3 Permanent TLS keys

Remove all proof-owned permanent TLS keys, including the
enrolled and unenrolled slots.

Known application tags include:

```text
org.example.lisa.proof.tls-key
org.example.lisa.proof.tls-key.unenrolled
```

Remove the actual persistent private-key items where
authorized, including Secure Enclave-backed Keychain items.

Removing a stored reference, fingerprint or preference alone
is insufficient.

### 7.4 Trial TLS keys

Discover and remove every safely attributable abandoned
trial key.

The current trial namespace is:

```text
org.example.lisa.proof.tls-key.trial.<UUID>
```

Enumeration shall operate independently of the surviving
trial journal.

Cover multiple abandoned trials, partially created trials
and interrupted cleanup.

### 7.5 Certificates

Remove corresponding proof-owned certificates, including
permanent and trial certificates.

Known labels include:

```text
Lisa proof-only TLS certificate
Lisa proof-only TLS certificate (unenrolled)
Lisa proof trial org.example.lisa.proof.tls-key.trial.<UUID>
```

Account for keys without certificates, certificates without
keys and duplicate or partially provisioned resources.

### 7.6 Ownership safeguards

Every destructive Keychain operation shall use sufficiently
specific ownership constraints.

Use the correct Keychain implementation, access group,
item class, service, account, application tag, certificate
identity and other applicable attributes.

Do not use broad private-key deletion queries.

Do not delete arbitrary certificates based solely on a
loosely matching human-readable label.

Do not remove unrelated application credentials, system
credentials, production Lisa credentials, Apple Developer
certificates, provisioning profiles or development signing
keys.

Unexpected or ambiguous ownership shall be reported for
review.

### 7.7 Keychain verification

After deletion, independently query the supported resource
classes again.

Distinguish:

- Successfully removed.
- Previously absent.
- Still present.
- Access denied.
- Device locked.
- Missing entitlement.
- Unknown ownership.
- Query failure.
- Unavailable signing group.

An authorization failure or unavailable query shall never
be converted into successful absence.

## 8. Application-local data cleanup

Remove all safely attributable proof-generated application
state, including:

- Synthetic device identity metadata.
- Cached proof cards.
- Peer roster entries.
- Peer activation and revocation state.
- Device labels.
- Design B pins and certificate metadata.
- Shared proof setup.
- Run context.
- Installation bindings and installation markers.
- Permission attempts and observations.
- Pending or incomplete proof exercises.
- Recovery journals.
- Trial metadata.
- FETCH and Nearby results.
- Evidence files and exported result files.
- Proof-specific application caches.
- Proof-generated temporary resources.

Known preference keys include:

```text
proof.run-context
proof.label
proof.designB.pin
proof.roster.cards
proof.roster.inactive
```

Known storage locations include:

```text
Library/Application Support/LisaProof-Recovery.json
Documents/LisaProof/<run-id>/results.jsonl
Documents/LisaProof/<run-id>/evidence.jsonl
```

Inspect all historical supported storage locations.

Cleanup shall operate safely on missing, malformed,
incomplete and legacy recovery records.

Unreadable metadata shall not be trusted as a source of
arbitrary deletion paths.

Do not instantiate normal result writers or recovery models
merely to discover whether files exist if doing so would
create new persistent state.

## 9. Host-side cleanup

### 9.1 Run store

Discover all safely identifiable owner-test runs, including
fixture runs, device runs, interrupted runs and abandoned
runs.

Cover:

- Run directories.
- Run metadata.
- Action ledgers.
- SQLite sidecars.
- Evidence directories.
- Results and observations.
- Apple evidence journals.
- Attempt journals.
- Installation records.
- Reports and summaries.
- Diagnostics and redacted publications.
- Run-specific checkpoints.
- Run-specific lock artifacts after safe quiescence.

Preserve user-authored configuration and unrelated files.

### 9.2 Historical execution workspaces

Discover all safely attributable historical try directories,
including the applicable resources under:

```text
`/LisaVerify/x1a3/
`/lisa-x1a3-try*/
```

Support the actual configured locations, including:

```text
LISA_VERIFY_HOME
LISA_X1_TRY_ROOT
LISA_X1_WORKTREE_ROOT
```

Cover historical try ledgers, activation files, copied
execution configuration, generated projects, build logs,
DerivedData, test bundles and abandoned setup artifacts.

A missing run record shall not prevent discovery of an
independently attributable execution workspace.

### 9.3 Git worktrees

Support safe removal of owner-test-only worktrees and their
obsolete registrations.

Verify ownership through the repository's actual Git
metadata and applicable harness provenance.

Protect:

- The primary source checkout.
- Unrelated worktrees.
- Branches.
- Uncommitted source modifications.
- Untracked owner files.
- Unexpected ignored files.
- Independent commits.
- Locked worktrees.
- Git repository configuration.

Do not use an unrestricted worktree prune when it could
affect unrelated registrations.

Do not use forced deletion to conceal a worktree ownership
or modification dispute.

### 9.4 Xcode-generated resources

Discover and remove safely attributable proof-generated
resources, including:

- Dedicated per-try DerivedData.
- Historical test and launch result bundles.
- Proof application build products.
- Proof-specific test runner products.
- Proof-specific generated metadata.
- Historical proof-specific build artifacts.

Use actual workspace attribution and build-product identity.

A shared DerivedData directory containing ordinary Lisa
development products shall never be deleted wholesale merely
because its name contains Lisa.

Preserve unrelated Xcode resources and unrelated projects.

### 9.5 Exports and external copies

Discover and handle known harness-owned export locations,
including applicable resources under `OwnerTests-Results/`.

Support owner-selected additional export locations.

Identify copies requiring separate owner action, including
files transferred through Files, Finder, AirDrop, iCloud
Drive or other external storage.

Do not indiscriminately delete files named results.jsonl,
evidence.jsonl, diagnostic.json or similarly generic names.

Do not search unrelated private locations without appropriate
access and authorization.

## 10. Cross-device coordination

The host harness shall provide a coherent cleanup workflow
covering all participating destinations.

Provide destination-specific status for:

- Mac.
- iPhone.
- iPad.
- Applicable simulators.
- Additional historical destinations, where known.

Support discovery of currently reachable destinations and
declaration of previously used destinations whose execution
records are missing.

The owner shall receive exact instructions for any operation
that must occur on a physical device.

Use supported platform facilities.

Do not attempt to bypass application sandboxing, signing,
Keychain access controls or physical-device authorization.

Where local execution is necessary, provide a bounded
device-side workflow and a means of returning or recording
its cleanup outcome.

Distinguish independently verified device results from
owner-reported completion.

The host shall never infer successful device cleanup from:

- Deletion of a local run directory.
- Successful application uninstallation.
- Device disconnection.
- Absence of a current installation.
- Absence of a historical run record.
- A successful cleanup on another device.

## 11. Operation ordering and owner confirmation

### 11.1 Discovery

The initial comprehensive cleanup command shall be
non-destructive.

It shall identify:

- Selected devices.
- Known test-data categories.
- Historical and orphaned resources.
- Active operations.
- Inaccessible destinations.
- Ownership ambiguities.
- Resources requiring manual intervention.
- Evidence that will be permanently discarded.

Discovery shall not create new proof identities, rotate
installation tokens, issue verification checkpoints or
materialize an otherwise absent verification environment.

### 11.2 Confirmation

The comprehensive cleanup operation shall require a
deliberate, unambiguous owner confirmation.

Clearly communicate permanent loss of:

- Previous verification evidence.
- Previous results.
- Synthetic proof identities.
- Existing proof enrollment.
- Prior installation qualifications.
- Existing proof-session continuity.

Revalidate the selected resources immediately before
destructive execution.

A materially changed inventory requires renewed review.

### 11.3 Ordering

Preserve the capabilities, signing information, installation
products and coordination metadata needed to complete the
remaining cleanup.

Perform device-side protected-resource cleanup before
removing the last usable supporting copy of the proof
application or its required deployment resources.

Quiesce relevant operations before deleting their active
resources.

Ensure no background task can recreate deleted proof state
during cleanup.

Remove obsolete host-side coordination metadata only after
its remaining responsibilities have been resolved.

Provide explicit supported handling for partial execution
when a destination remains offline.

### 11.4 Application removal

Following successful protected-resource cleanup and
verification, provide supported instructions or authorized
mechanisms to uninstall the proof application and dedicated
test runners.

Cover both physical devices and simulators.

Do not require removal of the production Lisa applications.

Do not represent uninstallation as independent proof that
Keychain cleanup succeeded.

## 12. Filesystem and concurrency safety

Before every destructive operation, independently validate
resource ownership, canonical location and object identity.

Protect against:

- Symbolic-link traversal.
- Path traversal.
- Unexpected filesystem aliases.
- Replaced parent directories.
- Cross-run substitution.
- Cross-device substitution.
- Forged manifests.
- Untrusted configuration paths.
- Incorrect Git worktree registration.
- Concurrent filesystem replacement.
- Unsafe hard-link behavior.
- Active writers.
- Concurrent cleanup operations.
- Active verification checkpoints.
- Automatic restoration by another process.

Use appropriate locking and revalidation.

A cleanup operation shall not remove an active lock in a
manner that permits a second process to acquire contradictory
ownership.

Never implement comprehensive cleanup as unrestricted
recursive deletion based on a directory name or glob alone.

A malformed or missing ownership record requires independent
attribution or an explicit unresolved status.

## 13. Interruption, idempotence and recovery

Cleanup shall be idempotent.

Repeated cleanup of an already cleaned environment shall
not create new identities, produce fabricated failures or
damage unrelated resources.

Support safe recovery from interruptions:

- Before confirmation.
- During Keychain removal.
- Between key and certificate removal.
- During application-local deletion.
- During execution-workspace removal.
- During host-side ledger removal.
- Following device disconnection.
- During final verification.

Re-discover actual remaining resources after interruption.

Any cleanup-specific persistent state shall be minimal,
protected, attributable and removable when no longer needed.

A cleanup journal shall not become a permanent replacement
for the test data the owner requested to remove.

An interrupted operation shall never establish successful
cleanup solely from the previous intention to delete.

## 14. Evidence lifecycle and verification integrity

Comprehensive cleanup permanently abandons the selected
verification environment.

Once destructive cleanup begins, affected evidence shall
not subsequently be presented as currently valid for
publication or sign-off.

Prevent partial cleanup from leaving a falsely eligible
remaining run.

Preserve the distinction between:

- An intentionally discarded run.
- A failed verification action.
- A historical integrity violation.
- A retired historical copy under Amendment 5.
- An interrupted cleanup operation.
- A clean environment with no previous verification credit.

Cleanup is not remediation of a failed test.

Cleanup shall not:

- Convert a failed action into a pass.
- Alter a historical verdict to obtain credit.
- Reclassify original evidence as redundant.
- Retire a missing original under Amendment 5.
- Restore an invalidated installation.
- Suppress a pending blocker while retaining dependent credit.
- Transfer historical credit to a new run.

After comprehensive cleanup, the next owner verification
shall begin with fresh verification state and independently
establish all required evidence.

Prior proposal decisions, project governance and development
authorization shall not be inferred from the absence of
discarded test records.

Ensure that cleanup of historical numbering records cannot
cause unsafe reuse or collision with surviving execution
environments.

## 15. Cleanup results and privacy

Provide a clear per-device and per-category report.

At minimum distinguish:

| Status | Meaning |
|---|---|
| REMOVED AND VERIFIED | A previously identified resource was removed and its absence independently verified |
| ALREADY ABSENT | A successful authoritative inspection established absence |
| STILL PRESENT | The resource remains after attempted cleanup |
| BLOCKED | A known condition prevents safe cleanup |
| UNAVAILABLE | The destination or required authority is unavailable |
| OWNER ACTION REQUIRED | A platform-supported manual operation remains necessary |
| UNVERIFIED | Available evidence cannot establish the result |
| CANCELLED | The owner declined the destructive operation |
| INTERRUPTED | Execution began but did not complete |

Provide actionable explanations and supported recovery steps.

Do not expose:

- Private keys.
- Keychain secret values.
- Discovery secrets.
- Raw credentials.
- Unnecessary device identifiers.
- Sensitive filesystem paths in shared reports.
- Personal account information.

An optional redacted cleanup receipt may be provided.

The receipt shall contain no secret material and shall not
restore verification evidence or confer owner-test credit.

Allow the owner to complete cleanup without retaining a
permanent cleanup report.

Do not return an unconditional comprehensive success when
required destinations or attributable resources remain
unresolved.

## 16. Platform limitations

Explicitly account for platform-managed resources that may
be inaccessible to the harness.

Examples include:

- An unavailable historical signing access group.
- An unreachable physical device.
- An application container outside the current entitlement.
- Operating-system-managed privacy decisions.
- Historical device backups.
- External copies outside the selected locations.
- System-managed logs and caches.
- Previously disconnected or unavailable simulators.

Provide supported owner instructions where possible.

Do not require:

- Erasing an entire physical device.
- Resetting all device privacy settings.
- Resetting the entire Keychain.
- Removing the owner's Apple Developer credentials.
- Erasing all simulators.
- Disabling platform security controls.

Clearing application data does not establish that the
operating system will present every first-use permission
prompt again.

Document that distinction.

## 17. Mandatory regression coverage

The following regressions are mandatory.

### 17.1 Persistent identity and historical cleanup

| ID | Required scenario |
|---|---|
| AM6-01 | Fresh installation with no prior test data |
| AM6-02 | Fully enrolled proof installation |
| AM6-03 | Previous application deleted while Keychain items survive |
| AM6-04 | Previous application deleted and Keychain items absent |
| AM6-05 | Existing TLS key with missing saved enrollment pin |
| AM6-06 | Existing pin with missing TLS key |
| AM6-07 | Missing recovery file with surviving proof setup |
| AM6-08 | Corrupt recovery file |
| AM6-09 | Inconsistent enrolled device ID |
| AM6-10 | Previous run directory missing |
| AM6-11 | Previous installation journal missing |
| AM6-12 | Historical supported bundle identifier |
| AM6-13 | Different inaccessible signing prefix |
| AM6-14 | Multiple historical installations |
| AM6-15 | Existing startup integrity error |
| AM6-16 | Cleanup launch creates no new proof resources |

### 17.2 Keychain ownership and removal

| ID | Required scenario |
|---|---|
| AM6-17 | All five known generic-password accounts |
| AM6-18 | Partial generic-password account set |
| AM6-19 | Permanent enrolled TLS key |
| AM6-20 | Permanent unenrolled TLS key |
| AM6-21 | Multiple orphaned trial keys |
| AM6-22 | Trial keys without a surviving journal |
| AM6-23 | Certificate without private key |
| AM6-24 | Private key without certificate |
| AM6-25 | Duplicate or partially provisioned certificate resources |
| AM6-26 | Unrelated Keychain items sharing superficially similar names |
| AM6-27 | Unrelated application private keys and certificates |
| AM6-28 | Locked device or temporarily unavailable Keychain |
| AM6-29 | Missing entitlement or authorization refusal |
| AM6-30 | Unexpected Keychain query failure |
| AM6-31 | Post-deletion re-query reveals a surviving item |
| AM6-32 | Second cleanup following successful removal |

### 17.3 Application storage and recovery

| ID | Required scenario |
|---|---|
| AM6-33 | Multiple historical per-run Documents directories |
| AM6-34 | Existing preference and roster state |
| AM6-35 | Incomplete evidence and results files |
| AM6-36 | Unknown file in an otherwise recognized location |
| AM6-37 | Unexpected symbolic link in proof storage |
| AM6-38 | Recovery-state recreation attempted during cleanup |
| AM6-39 | Interrupted cleanup after Keychain removal |
| AM6-40 | Relaunch in cleanup mode after successful deletion |

### 17.4 Host resources

| ID | Required scenario |
|---|---|
| AM6-41 | Multiple fixture and physical-device runs |
| AM6-42 | Historical try without an original run record |
| AM6-43 | Failed or incomplete try setup |
| AM6-44 | Custom harness home and independent try/worktree roots |
| AM6-45 | Clean historical test-only Git worktree |
| AM6-46 | Missing worktree with a stale registration |
| AM6-47 | Dirty worktree containing owner changes |
| AM6-48 | Unrelated or locked Git worktree |
| AM6-49 | Dedicated test DerivedData |
| AM6-50 | Shared DerivedData containing ordinary Lisa products |
| AM6-51 | Recognized historical proof exports |
| AM6-52 | Unrelated files with similar export names |
| AM6-53 | Original configuration and signing settings preserved |
| AM6-54 | Malformed run ownership metadata |
| AM6-55 | Replaced parent directory or filesystem alias |
| AM6-56 | Forged path escaping the authorized root |

### 17.5 Coordination and authorization

| ID | Required scenario |
|---|---|
| AM6-57 | Complete Mac, iPhone and iPad workflow |
| AM6-58 | Previously used simulator |
| AM6-59 | Disconnected physical device |
| AM6-60 | Application previously uninstalled on one device |
| AM6-61 | Partial cleanup followed by supported resumption |
| AM6-62 | Non-destructive comprehensive preview |
| AM6-63 | Confirmation refused or cancelled |
| AM6-64 | Inventory changes after confirmation |
| AM6-65 | Concurrent verification action |
| AM6-66 | Concurrent cleanup invocation |
| AM6-67 | Interrupted host removal |
| AM6-68 | Attempted reuse of an obsolete confirmation |

### 17.6 Evidence integrity and regression preservation

| ID | Required scenario |
|---|---|
| AM6-69 | Existing single-run cleanup preserves unrelated runs |
| AM6-70 | Existing single-run cleanup confirmation semantics |
| AM6-71 | Cleanup of previously failed verification evidence |
| AM6-72 | Cleanup of permanently invalidated historical evidence |
| AM6-73 | Cleanup following Amendment 5 historical-copy retirement |
| AM6-74 | Partial cleanup cannot leave a falsely publishable run |
| AM6-75 | Publication and cleanup race |
| AM6-76 | Historical installation qualification cannot be restored |
| AM6-77 | Fresh execution after complete cleanup receives no historical credit |
| AM6-78 | No unauthorized secret disclosure in cleanup reports |
| AM6-79 | All unaffected Amendments 1–5 regressions |
| AM6-80 | Complete synthetic reproduction of the observed Try 16 scenario and subsequent owner-authorized cleanup |

### 17.7 Required verification methodology

Exercise the actual production implementation of resource
discovery, ownership classification, authorization,
deletion, recovery, post-deletion inspection and reporting.

A separate duplicate implementation of the proposed cleanup
algorithm is insufficient.

Include negative controls demonstrating that the regression
verification detects at least:

- Treating application deletion as Keychain deletion.
- Treating missing metadata as proof of absence.
- Deleting unrelated Keychain resources.
- Deleting an entire shared DerivedData directory.
- Following an untrusted filesystem link.
- Automatically creating a replacement identity.
- Treating a disconnected device as successfully cleared.
- Silently discarding a dirty worktree.
- Reporting successful removal without reinspection.
- Granting verification credit after evidence destruction.

Use disposable synthetic resources and controlled test
boundaries.

Clearly distinguish:

- Actual production-path execution.
- Synthetic Keychain and Security framework responses.
- Real operations on disposable filesystem fixtures.
- Simulated deployment behavior.
- Apple SDK compilation and type-checking.
- Physical Apple-platform execution.
- Remaining owner-controlled verification.

Synthetic success shall not establish physical-device
cleanup or owner verification credit.

### 17.8 Required Try 16 reproduction

Construct a controlled fixture representing:

1. A previously provisioned proof installation.
2. Existing proof identity material.
3. Removal of application-local enrollment or recovery state.
4. Survival of one or more historical Keychain items.
5. Installation of a subsequent proof application.
6. Normal startup refusing inconsistent identity state.
7. Successful independent access to cleanup mode.
8. Discovery of the surviving test-owned resources.
9. Explicit cleanup authorization.
10. Removal of all attributable accessible proof resources.
11. Independent verification of absence.
12. Relaunch in cleanup mode without resource recreation.
13. A subsequent clean proof initialization.

Exercise the supported alternatives for the historical
foreign-state error.

Do not claim that a synthetic reproduction independently
proves the precise historical platform behavior.

## 18. Documentation and owner handoff

Review and update all applicable documentation and governed
development records, including:

- Harness/README.md
- Harness/docs/CLEANUP.md
- Harness/docs/SETUP-APPLE.md
- Harness/docs/RESULTS.md
- docs/DECISIONS.md
- docs/VERIFICATION-SCENARIOS.md
- docs/REQUIREMENTS-MATRIX.md
- R2-CHECKPOINT.md

Record this amendment under the applicable D-78 and D-79
decision history, with appropriate references to D-54.

Correct the inaccurate mobile Keychain deletion assumption.

Document the difference between single-run cleanup,
installation replacement, interrupted trial cleanup and
comprehensive owner-test decommissioning.

Provide a dedicated step-by-step owner procedure containing:

1. Preparation on the Mac.
2. Non-destructive discovery.
3. Deployment of the cleanup-capable LisaProof build.
4. Mac protected-resource cleanup.
5. Physical iPhone protected-resource cleanup.
6. Physical iPad protected-resource cleanup.
7. Historical simulator cleanup.
8. Verification on each destination.
9. Proof application and test-runner removal.
10. Host-side cleanup.
11. External export and residual-resource review.
12. Final independent verification.
13. Starting a completely fresh verification environment,
    only when separately requested by the owner.

For every step provide:

- Exact commands or visible application controls.
- Expected output.
- Success criteria.
- Stop conditions.
- Supported recovery procedures.

The owner shall be able to perform the procedure without
manually writing Swift, editing application source files,
executing debugger expressions or authoring cleanup scripts.

## 19. Scope exclusions and completion criteria

This amendment does not authorize:

- General Lisa feature development.
- Resumption of M3.
- Production application reset functionality.
- Changes to unrelated R1 or R2 functionality.
- Changes to pending Design A policy decisions.
- Relaxation of ordinary evidence integrity requirements.
- An automatic production credential reset.
- Access to personal account credentials.
- Destructive operations against actual owner resources
  during implementation.
- Automatic acceptance of X1.
- GitHub writes, pushes, pull requests or remote repository
  modification.

Implementation may be reported complete only when:

1. The amendment has been stored and separately committed.
2. The baseline and historical storage behavior have been
   independently investigated.
3. Permanent integrated cleanup is implemented.
4. Cleanup remains accessible despite normal startup failure.
5. Historical orphaned test resources are supported.
6. Keychain, Secure Enclave key references and certificate
   ownership are handled safely.
7. Application-local cleanup is implemented.
8. Host-side cleanup is implemented.
9. Cross-device coordination and residual reporting are
   implemented.
10. Explicit authorization and non-destructive preview are
    implemented.
11. Concurrency, interruption and idempotence are addressed.
12. Evidence abandonment cannot produce false verification
    credit.
13. Applicable mandatory regression scenarios are executed
    and accurately reported.
14. Documentation and governed records are updated.
15. The owner receives a complete executable cleanup guide.
16. Actual owner data remains untouched during implementation.
17. Remaining physical-device observations are explicitly
    identified.

Implementation completion, physical cleanup verification
and X1 owner acceptance are separate statuses.

Successful implementation shall not authorize automatic
execution of cleanup against owner devices.
