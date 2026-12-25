# Security Policy

## Supported Versions

| Version | Supported |
|---|---|
| `0.9.5` / `main` (pre-1.0) | Yes |
| `< 0.9.0` | No — please upgrade to the latest release |

## Security Model

DOpus is a local-first desktop file manager with no cloud backend or telemetry:

- **Unix IPC (`dopus.sock`):** Created with `umask(0o177)` and `0600` permissions, enforces `getpeereid` UID matching, clears inherited `O_NONBLOCK` on accepted sockets, and applies 5-second read/write timeouts.
- **MCP Server:** Runs over stdio only (no network listener) and never performs destructive batch renames silently (`dopus_batch_rename_preview` is dry-run by default).
- **Archive Extraction:** Protects against Zip Slip path traversal and stages `.zip` creation/writes via temporary files before atomic swap.
- **Shell Templates:** `ParameterExpander` performs single-pass left-to-right expansion (no re-expansion) with quote-aware shell escaping and `nullDevice` stdin.
- **Debug Bridge:** Compiled out in Release builds (`#if DEBUG`); in Debug builds binds strictly to IPv4 loopback (`127.0.0.1`).
- **Sandbox Testing:** `DOPUS_SANDBOX_MODE=1` isolates automated E2E/UI suites from real user files, preferences, and iCloud sync.

## Reporting a Vulnerability

If you discover a security issue (e.g., command injection, Zip Slip, symlink escape, or IPC bypass):

1. **Please do not open a public issue with exploit details.**
2. Use GitHub's **Private Vulnerability Reporting** (**Security → Advisories → Report a vulnerability**) on this repository.
3. Include a minimal reproduction, affected version, macOS version, and expected vs. actual behavior.

We aim to acknowledge reports within 48 hours and coordinate a fix before public disclosure.
