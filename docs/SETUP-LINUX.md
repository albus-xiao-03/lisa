<!-- Reproducible Linux setup: the pinned Swift toolchain, system libraries, builds, tests, the offline demo, configuration and headless operation. -->
# Lisa — Linux setup

This guide covers CFG-03. It was written for Debian 13 on aarch64; other distributions need the equivalent packages.

Linux cannot build or validate the Apple apps. SwiftUI, App Intents, UserNotifications, Keychain and Siri exist only on Apple platforms, and the `Apps/` targets are built on a Mac (`docs/SETUP-APPLE.md`).

## 1. Toolchain

- **Version.** Lisa pins Swift **6.4.2**, recorded in `.swift-version`. That matches the owner's Xcode toolchain.
- **Install.** Install the official swift.org toolchain for your platform, following <https://www.swift.org/install/>. Verify the download's signature as the page describes.
- **Check.**

  ```sh
  swift --version      # Swift version 6.4.2 (swift-6.4.2-RELEASE)
  ```

The Swift driver links with `ld.gold`, so install `binutils-gold` if your distribution does not include it.

## 2. System libraries

| Package (Debian) | Version used | Needed for |
|---|---|---|
| `libsqlite3-dev` | 3.46.1 | The data store (DATA-02) |
| `libxml2-dev` | 2.9.14 | XML and HTML reading (feeds, HTML mail) |
| `libcurl4-openssl-dev` | 8.14.1, built with HTTP/2 through nghttp2 1.64.0 and OpenSSL 3.5.7 | Network adapters; APNs needs libcurl 8.10.0 or later with HTTP/2 (`lisa doctor` checks it) |
| `pkg-config` | 1.8.1 | Locating the libraries |
| `libicu-dev` | 76.1 | Foundation's text support |
| `openssl` | 3.5.7 | The persistent tests: certificates, keys and the TLS relay for their loopback servers |
| `nghttp2-server` (optional) | 1.64.0 | A local HTTP/2 test server for adapter verification |

For example:

```sh
sudo apt-get update
sudo apt-get install --no-install-recommends libsqlite3-dev libxml2-dev libcurl4-openssl-dev pkg-config libicu-dev openssl
```

Cryptography comes from swift-crypto 5.1.1, which vendors BoringSSL, so no system cryptography package is needed for it. Every third-party Swift package is pinned in `Package.resolved`.

## 3. Resolve and build

```sh
swift package resolve          # pinned versions from Package.resolved
swift build                    # debug
swift build -c release         # release
```

The `lisa` executable is at `.build/debug/lisa`, or at `.build/release/lisa` after a release build. `swift run lisa …` builds and runs it in one step.

## 4. Tests

The persistent suite in `Tests/LisaTests/` (376 tests) runs offline and uses synthetic data only (L02). It needs the `openssl` command, which generates the certificates and keys for its loopback servers at run time. The recorded results come from these commands (on x86-64 the directories end in `x86_64`):

```sh
swift build --build-tests
.build/out/Products/Debug-linux-aarch64/LisaTests-test-runner --testing-library swift-testing
swift build -c release --build-tests
.build/out/Products/Release-linux-aarch64/LisaTests-test-runner --testing-library swift-testing
```

Add `--filter <suite or test>` to run part of the suite, for example `--filter L20`. Suites are named by their acceptance test (R1 §16.1), and each test is tagged with its kind: unit, integration, recovery, acceptance or adapter.

## 5. The offline demonstration

```sh
swift run lisa demo --data-dir /tmp/lisa-demo
```

- **No setup.** The demo needs no accounts, credentials or network access (DEMO-01, CFG-02). It uses its own data directory, synthetic identities and the bundled `Fixtures/`.
- **What it shows.**
  - It imports mail, a calendar and news, and removes duplicates.
  - It identifies an event proposal, plans the day, and composes the readable and spoken briefs.
  - It captures every intended delivery as a dry run.
  - It shows an acknowledgement from one synthetic device suppressing the other device's pending delivery.
  - It restarts and verifies that nothing was duplicated.
- **Output.** Add `--json` for machine-readable output. The exit code is 0 when every check passes.

## 6. Configuration

1. Copy `config.example.json5` to a private location, for example `~/.config/lisa/config.json5` with mode `0600`.
2. Edit it. Every section is commented. Secrets are references (`env:NAME` or `file:/path`), never values.
3. Validate it:

   ```sh
   lisa doctor --config ~/.config/lisa/config.json5
   ```

   `doctor` reports every invalid setting with its path and a fix. It reports which capabilities are available, and whether every secret reference resolves. It never shows a secret's value, and never sends anything.

Delivery stays dry-run until a channel's mode is deliberately set to `live` (`docs/OPERATIONS.md`).

## 7. Headless operation

```sh
lisa run-once --config ~/.config/lisa/config.json5    # one bounded cycle
lisa serve --config ~/.config/lisa/config.json5       # the host runtime and API (Phase 7)
lisa status --config ~/.config/lisa/config.json5      # runtime and source state
```

- **Single writer.** Only one process may write a data directory at a time (`docs/OPERATIONS.md`).
- **Stopping.** Stop `serve` with `SIGINT` or `SIGTERM`; the current cycle finishes first.

## 8. Backup and restore

```sh
lisa backup --config ~/.config/lisa/config.json5 --output ~/lisa-backups
lisa restore --config ~/.config/lisa/config.json5 ~/lisa-backups/lisa-backup-<timestamp>.sqlite
```

Restore requires that no host is running. It keeps the replaced database beside the restored one.

## 9. Lisa Core (R2)

Core mode makes the host its dataset's **Lisa Core**. Every change to a task, idea, capture or preference is then decided in Core's signed ledger, and enrolled devices sync with Core under `/v2` (`docs/API.md`, `docs/SYNC-PROTOCOL.md`).

> **Development state.** Core enrolls devices under `/v2` (M3d). Apps paired by R1's pairing keep using v1, whose changes Core decides through its converter (M3f4). Moving an updated app from its v1 pairing to `/v2` is a later step of R2 (M9).

1. **Use a new, empty data directory.** Core mode creates its dataset only there. It refuses a data directory that holds records of an earlier Lisa; this version does not convert them. A host without Core mode refuses a Core data directory.
2. **Create Core's two keys**, readable only by the owner:

   ```sh
   umask 077
   openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out ~/.config/lisa/core-signing.pem
   openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out ~/.config/lisa/core-export.pem
   ```

   - The **signing key** signs Core's ledger and rosters. Keep a protected copy: Core refuses any other key, and recovering from its loss means re-anchoring every device.
   - Devices wrap their protected exports to the **export key**, and pairing proves possession of it.
3. **Configure native TLS** (`api.tls.mode "native"`) on the address devices reach, such as a VPN address. Devices pin the certificate's public key, so no certificate authority is needed.
4. **Configure the `core` section** (`config.example.json5`):

   ```json5
   core: {
     enabled: true,
     origin: "https://lisa.vpn.example:8443",
     signingKeySecret: "file:/home/owner/.config/lisa/core-signing.pem",
     exportKeySecret: "file:/home/owner/.config/lisa/core-export.pem",
   },
   ```

   `origin` is the address devices use, with `https`, a host and an optional port. Run `lisa doctor` to validate the configuration.
5. **Changing the TLS key.** Devices accept only the keys that Core's roster pins.
   1. Make the new key and certificate. Compute the key's pin:

      ```sh
      openssl x509 -in next.pem -pubkey -noout | openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | openssl base64
      ```

   2. Add the pin to `core.nextTLSKeyPins` (at most three) and restart. The next roster publishes it beside the current key's pin, and `lisa core status` lists both.
   3. Once devices have refreshed their trust, install the new certificate and key, remove the pin, and restart.

   At every start Core publishes a new roster only if the origin, the pins or the export key changed.
6. **Backups.** `lisa backup` copies a Core dataset as usual. `lisa restore` refuses to restore a backup that holds a Core dataset, and refuses to replace one, because restoring an older Core database would rewind what devices have confirmed. Core's own recovery, under a new recovery epoch, is a later step of R2.
7. **Inspect Core and revoke devices.**

   ```sh
   lisa core status
   lisa core devices
   lisa core revoke <installation>
   ```

   - `status` shows the dataset, the roster, the origin and the TLS pins devices are given.
   - `devices` lists each installation with how far it has synchronized.
   - `revoke` ends an installation's authority for good. Copy the ID from `lisa core devices` as it is printed, even
     when it begins with `-`.
   - The commands work whether or not `lisa serve` runs. With no host running, `status` and `devices` only read the data directory. With `lisa serve` running, they ask it, after checking that it serves this data directory and dataset (`docs/OPERATIONS.md`).
