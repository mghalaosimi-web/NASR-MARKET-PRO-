# LAN Transport and Local Secret Protection — Release Gates

Date: 2026-12-06  
Status: security assessment and implementation plan; **not an implementation approval**.

## Verified current implementation

### Transport
- `AbdulmalikErpServer.start()` calls `shelf_io.serve(..., InternetAddress.anyIPv4, ...)`.
- The server therefore listens on all IPv4 interfaces using the plain HTTP server API.
- The realtime endpoint is registered as `/api/ws`; it authenticates the request before upgrading, but the transport is still the same unencrypted HTTP listener.
- Authentication tokens are bearer credentials. On a shared or hostile LAN, plaintext transport exposes credentials and business data to network observers.

### Secret encryption
- `SecretBox` is a project-specific HMAC-SHA256 counter-mode construction with a truncated HMAC tag. It is not a standard, independently reviewed AEAD construction.
- The `secret_key` is generated and stored in the SQLite `settings` table.
- Because the ciphertext and key are stored in the same database file, copying the database or backup also copies the decryption key. This does not provide meaningful protection against an offline reader of that database/backup.
- The `cryptography` package is already declared in `source/pubspec.yaml`, but a package dependency alone is not a migration or a secure key-management solution.

### Client credentials and isolate boundary
- The client bearer token is persisted through `SharedPreferences` in `AppConfig`; this is ordinary application preferences storage, not an OS-backed secret store.
- `ServerHost` starts the HTTP server in a separate Dart isolate. The server currently opens SQLite and reads the legacy encryption key from that isolate.
- A future key-store integration must not assume a Flutter platform plugin can be invoked from this server isolate. Define and test the platform-channel/isolate boundary first; do not silently fall back to SQLite, preferences, or backup files for key material.
- The discovery responder broadcasts an HTTP URL over UDP, and the client reconstructs an `http://` endpoint from the response. Discovery therefore needs a trusted server-identity bootstrap, not merely a scheme substitution.
- The Android main manifest currently enables `usesCleartextTraffic`. Removing that flag before the client transport, local setup flow, discovery and WebSocket paths are migrated would break existing LAN connections rather than secure them.

## Required implementation sequence

### P0 — Transport security
1. Introduce an explicit server transport configuration with HTTPS as the required mode for non-loopback/LAN listening.
2. Keep any HTTP listener loopback-only for setup/health flows; do not silently expose plaintext HTTP on `0.0.0.0`.
3. Support a managed certificate lifecycle: per-shop/local CA or owner-provisioned certificate, renewal, rotation, and a recovery path.
4. Update every client transport, including WebSocket, to use TLS and validate the server identity. Do not disable certificate validation or accept arbitrary self-signed certificates.
5. Ensure bearer tokens are never placed in URLs, logs, analytics, or discovery broadcasts. WebSocket authentication must use a supported secure handshake mechanism.
6. Add tests proving LAN plaintext requests are rejected, trusted TLS succeeds, untrusted/expired/wrong-host certificates fail, and WebSocket follows the same policy.

### P0 — Secret protection
1. Replace the custom construction with a standard AEAD primitive (for example AES-256-GCM) from the existing `cryptography` dependency.
2. Define a versioned envelope containing format version, key identifier, nonce, ciphertext, and authentication tag. Bind record context (such as ticket ID and field name) as associated data to prevent ciphertext relocation.
3. Move the data-encryption key outside SQLite into an OS-backed secret store. Required platform design must cover Windows DPAPI/Credential Manager, macOS Keychain, Linux Secret Service (with a documented headless fallback policy), and Android Keystore.
4. Do not fall back to storing the plaintext key beside ciphertext in SQLite or in the backup archive. If a secure store is unavailable, fail closed for new writes and clearly report the limitation.
5. Define backup/restore behavior: backups contain encrypted records but never the master key; restoring on another machine requires an authenticated key-transfer/recovery procedure.
6. Implement dual-read migration: recognize legacy records, decrypt with the legacy key only when available, re-encrypt with AEAD, verify round-trip, and commit atomically. Preserve a recoverable backup and never delete legacy data until migration verification succeeds.
7. Add tamper, wrong-key, nonce uniqueness, AAD mismatch, interrupted migration, key rotation, missing-key, and backup portability tests.

### P1 — Operational acceptance
- Run the full test suite and Windows packaging/installer smoke tests.
- Exercise first install, upgrade, restart, restore to same host, restore to a replacement host, certificate renewal, and key recovery using disposable test-shop data.
- Perform a LAN capture test to verify credentials and business payloads are not visible in plaintext.
- Record the tested OS versions and exact certificate/key recovery procedure.

## Explicit non-goals for this change
- This document does not change production code, database schema, existing secrets, certificates, or live shop data.
- It does not authorize a production migration, deployment, or release.
- Passing CI is not proof of TLS deployment, secure key storage, or operational restore readiness.

## Exit criteria
Do not mark the product production-ready until both P0 tracks have implementation PRs, automated regression tests, and documented end-to-end acceptance evidence on supported platforms.
