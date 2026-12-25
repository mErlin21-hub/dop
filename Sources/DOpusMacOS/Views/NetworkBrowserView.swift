import DOpusCore
import SwiftUI

/// Popover presented from the top toolbar Network button (`⌘K`).
/// Lists mounted network shares, Bonjour-discovered LAN servers, and a Connect to Server form.
struct NetworkBrowserView: View {
    let onNavigate: (URL) -> Void
    let onDismiss: () -> Void

    @StateObject private var viewModel = NetworkBrowserViewModel()
    @State private var serverAddress = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    connectSection

                    if let error = viewModel.errorMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                            Text(error)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        .foregroundStyle(.red)
                        .padding(8)
                        .background(Color.red.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    mountedSharesSection
                    discoveredServersSection
                }
                .padding(12)
            }
            .frame(maxHeight: 380)

            Divider()
            footer
        }
        .frame(width: 360)
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "network")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text("Network")
                .font(.headline)
            Spacer()
            if viewModel.isScanning {
                ProgressView()
                    .controlSize(.small)
            }
            Button {
                viewModel.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help("Refresh")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Connect to Server

    private var connectSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Connect to Server")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                TextField("smb://server/share", text: $serverAddress)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit { connectAddress(serverAddress) }

                Button {
                    connectAddress(serverAddress)
                } label: {
                    if viewModel.isConnecting {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 48)
                    } else {
                        Text("Connect")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    viewModel.isConnecting ||
                    serverAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }

            if !viewModel.recentServers.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Recent Servers")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)

                    ForEach(viewModel.recentServers, id: \.self) { recent in
                        RecentServerRow(
                            address: recent,
                            onConnect: { connectAddress(recent) },
                            onRemove: { viewModel.removeRecent(recent) }
                        )
                    }
                }
            }
        }
    }

    // MARK: - Mounted shares

    private var mountedSharesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Mounted Network Shares")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if viewModel.mountedShares.isEmpty {
                Text("No network shares mounted")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 2)
            } else {
                VStack(spacing: 3) {
                    ForEach(viewModel.mountedShares) { share in
                        HStack(spacing: 8) {
                            Button {
                                onNavigate(share.url)
                                onDismiss()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "externaldrive.connected.to.line.below")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(share.name)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if let remote = share.remoteURLString {
                                            Text(remote)
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                viewModel.eject(share)
                            } label: {
                                Image(systemName: "eject.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Eject")
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.primary.opacity(0.04))
                        )
                    }
                }
            }
        }
    }

    // MARK: - Bonjour servers

    private var discoveredServersSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Local Network")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if viewModel.discoveredServers.isEmpty {
                Text(viewModel.isScanning ? "Scanning local network…" : "No local servers discovered")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 2)
            } else {
                VStack(spacing: 3) {
                    ForEach(viewModel.discoveredServers) { server in
                        Button {
                            Task {
                                if let mounted = await viewModel.connect(to: server) {
                                    onNavigate(mounted)
                                    onDismiss()
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "server.rack")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18)
                                Text(server.name)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(server.protocolLabel)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.07))
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.primary.opacity(0.04))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isConnecting)
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Button {
                onNavigate(URL(fileURLWithPath: "/Volumes"))
                onDismiss()
            } label: {
                Label("Browse /Volumes", systemImage: "internaldrive")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func connectAddress(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task {
            if let mounted = await viewModel.connect(address: trimmed) {
                onNavigate(mounted)
                onDismiss()
            }
        }
    }
}

private struct RecentServerRow: View {
    let address: String
    let onConnect: () -> Void
    let onRemove: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onConnect) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                    Text(address)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isHovered {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .onHover { isHovered = $0 }
    }
}
