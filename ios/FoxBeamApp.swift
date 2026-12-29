import SwiftUI
import UIKit
import MultipeerConnectivity

@main
struct FoxBeamApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

final class NearbySession: NSObject, ObservableObject {
    private let serviceType = "foxbeam-share"
    private let peerID = MCPeerID(displayName: UIDevice.current.name)
    private var session: MCSession!
    private var advertiser: MCNearbyServiceAdvertiser!
    private var browser: MCNearbyServiceBrowser!

    @Published var peers: [MCPeerID] = []
    @Published var status = "Ready"
    @Published var invitationFrom: String?
    @Published var receivedFiles: [URL] = []
    @Published var connectedPeers: [MCPeerID] = []
    @Published var pendingSharedFiles: [URL] = []

    private var invitationReply: ((Bool, MCSession?) -> Void)?

    override init() {
        super.init()
        session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: serviceType)
        advertiser.delegate = self
        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        browser.delegate = self
        refreshReceivedFiles()
    }

    func start() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
        status = "Searching for nearby FoxBeam iPhones…"
    }

    func stop() {
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        status = "Discovery stopped"
    }

    func invite(_ peer: MCPeerID) {
        browser.invitePeer(peer, to: session, withContext: nil, timeout: 30)
        status = "Requesting connection to \(peer.displayName)…"
    }

    func answerInvitation(accept: Bool) {
        invitationReply?(accept, accept ? session : nil)
        invitationReply = nil
        status = accept ? "Accepting connection…" : "Invitation declined"
        invitationFrom = nil
    }

    func sendFile(_ url: URL, to peer: MCPeerID) {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        do {
            try session.sendResource(at: url, withName: url.lastPathComponent, toPeer: peer) { error in
                DispatchQueue.main.async {
                    self.status = error == nil
                        ? "Sent \(url.lastPathComponent)"
                        : "Send failed: \(error!.localizedDescription)"
                }
            }
            status = "Sending \(url.lastPathComponent)…"
        } catch {
            status = "Could not send file: \(error.localizedDescription)"
        }
    }

    func refreshReceivedFiles() {
        let folder = documentsFolder
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil
        )) ?? []
        receivedFiles = urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
        refreshPendingSharedFiles()
    }

    func refreshPendingSharedFiles() {
        guard let shared = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.foxythefox.foxbeam"
        ) else {
            pendingSharedFiles = []
            return
        }
        let folder = shared.appendingPathComponent("IncomingShares", isDirectory: true)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil
        )) ?? []
        pendingSharedFiles = urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func sendPendingFile(_ url: URL, to peer: MCPeerID) {
        sendFile(url, to: peer)
    }

    private var documentsFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
}

extension NearbySession: MCSessionDelegate, MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String : String]?) {
        DispatchQueue.main.async {
            if !self.peers.contains(peerID) { self.peers.append(peerID) }
            self.status = "Found \(self.peers.count) nearby device(s)"
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.peers.removeAll { $0 == peerID } }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { self.status = "Discovery error: \(error.localizedDescription)" }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            self.invitationFrom = peerID.displayName
            self.invitationReply = invitationHandler
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { self.status = "Advertising error: \(error.localizedDescription)" }
    }

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                if !self.connectedPeers.contains(peerID) { self.connectedPeers.append(peerID) }
                self.status = "Connected to \(peerID.displayName)"
            case .connecting:
                self.status = "Connecting to \(peerID.displayName)…"
            case .notConnected:
                self.connectedPeers.removeAll { $0 == peerID }
                self.status = "Disconnected from \(peerID.displayName)"
            @unknown default:
                self.status = "Connection status changed"
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {
        DispatchQueue.main.async { self.status = "Receiving \(resourceName)…" }
    }

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        DispatchQueue.main.async {
            guard error == nil, let localURL = localURL else {
                self.status = "Receive failed: \(error?.localizedDescription ?? "Unknown error")"
                return
            }
            let safeName = URL(fileURLWithPath: resourceName).lastPathComponent
            let destination = self.documentsFolder.appendingPathComponent(safeName)
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: localURL, to: destination)
                self.refreshReceivedFiles()
                self.status = "Received \(safeName)"
            } catch {
                self.status = "Could not save file: \(error.localizedDescription)"
            }
        }
    }
}

struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(documentTypes: ["public.data", "public.content"], in: .open)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private let foxCyan = Color(red: 0.0, green: 0.82, blue: 0.96)

struct ContentView: View {
    @ObservedObject private var nearby: NearbySession
    @State private var showingPicker = false
    @State private var fileToShare: URL?

    init() { _nearby = ObservedObject(wrappedValue: NearbySession()) }

    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 0.02, green: 0.06, blue: 0.12).edgesIgnoringSafeArea(.all)
                ScrollView {
                    VStack(spacing: 20) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 62)).foregroundColor(foxCyan).padding(.top, 18)
                        Text("FoxBeam").font(.largeTitle.bold()).foregroundColor(.white)
                        Text("Nearby file sharing").foregroundColor(foxCyan)
                        Text(nearby.status).font(.subheadline).foregroundColor(.white)
                            .multilineTextAlignment(.center).padding(.horizontal)
                        HStack {
                            Button("Start discovery") { nearby.start() }
                                .buttonStyle(PlainButtonStyle()).padding(.horizontal, 14).padding(.vertical, 10).background(foxCyan).foregroundColor(.black).cornerRadius(10)
                            Button("Stop") { nearby.stop() }
                                .buttonStyle(PlainButtonStyle()).padding(.horizontal, 14).padding(.vertical, 9).background(Color.gray.opacity(0.25)).foregroundColor(.white).cornerRadius(10)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("NEARBY APPLE DEVICES").font(.caption.bold()).foregroundColor(.gray)
                            if nearby.peers.isEmpty {
                                Text("No FoxBeam iPhones found yet. Both devices must have FoxBeam open.")
                                    .font(.footnote).foregroundColor(.gray)
                            }
                            ForEach(nearby.peers, id: \.self) { peer in
                                HStack {
                                    Image(systemName: "iphone.gen3").foregroundColor(foxCyan)
                                    Text(peer.displayName).foregroundColor(.white)
                                    Spacer()
                                    Button("Connect") { nearby.invite(peer) }
                                        .buttonStyle(PlainButtonStyle()).padding(.horizontal, 10).padding(.vertical, 7).background(foxCyan.opacity(0.2)).foregroundColor(foxCyan).cornerRadius(8)
                                    Button {
                                        showingPicker = true
                                    } label: {
                                        Image(systemName: "paperplane.fill")
                                    }.disabled(!isConnected)
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            .padding().background(Color.white.opacity(0.06)).cornerRadius(14)

                        Button {
                            showingPicker = true
                        } label: {
                            HStack { Image(systemName: "doc.badge.arrow.up"); Text("Choose a file to send") }
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PlainButtonStyle()).padding(.horizontal, 14).padding(.vertical, 10).background(foxCyan).foregroundColor(.black).cornerRadius(10)
                        .disabled(connectedPeer == nil)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("SHARED FROM OTHER APPS").font(.caption.bold()).foregroundColor(.gray)
                            if nearby.pendingSharedFiles.isEmpty {
                                Text("Use Share in another app and choose FoxBeam. Shared items will appear here.")
                                    .font(.footnote).foregroundColor(.gray)
                            }
                            ForEach(nearby.pendingSharedFiles, id: \.self) { url in
                                HStack {
                                    Image(systemName: "square.and.arrow.down").foregroundColor(foxCyan)
                                    Text(url.lastPathComponent).foregroundColor(.white).lineLimit(1)
                                    Spacer()
                                    Button("Send") {
                                        if let peer = connectedPeer { nearby.sendPendingFile(url, to: peer) }
                                    }
                                    .disabled(connectedPeer == nil)
                                    .foregroundColor(foxCyan)
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            .padding().background(Color.white.opacity(0.06)).cornerRadius(14)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("RECEIVED FILES").font(.caption.bold()).foregroundColor(.gray)
                            if nearby.receivedFiles.isEmpty {
                                Text("Files you receive will appear here.")
                                    .font(.footnote).foregroundColor(.gray)
                            }
                            ForEach(nearby.receivedFiles, id: \.self) { url in
                                Button {
                                    fileToShare = url
                                } label: {
                                    HStack { Image(systemName: "doc"); Text(url.lastPathComponent) }
                                        .foregroundColor(.white)
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            .padding().background(Color.white.opacity(0.06)).cornerRadius(14)

                        Text("iOS prototype: encrypted Apple-to-Apple sharing using Multipeer Connectivity. Android interoperability and the shared Wi-Fi transport are not included yet. Keep FoxBeam open on both iPhones.")
                            .font(.footnote).foregroundColor(.gray).multilineTextAlignment(.center)
                    }.padding()
                }
            }
            .navigationBarHidden(true)
            .alert(item: invitationBinding) { name in
                Alert(
                    title: Text("Connection request"),
                    message: Text("\(name.value) wants to connect to FoxBeam."),
                    primaryButton: .default(Text("Accept")) { nearby.answerInvitation(accept: true) },
                    secondaryButton: .cancel(Text("Decline")) { nearby.answerInvitation(accept: false) }
                )
            }
            .sheet(isPresented: $showingPicker) {
                DocumentPicker { url in
                    showingPicker = false
                    if let peer = connectedPeer { nearby.sendFile(url, to: peer) }
                }
            }
            .sheet(item: Binding(
                get: { fileToShare.map(ShareableURL.init) },
                set: { fileToShare = $0?.url }
            )) { item in ShareSheet(url: item.url) }
        }
        .preferredColorScheme(.dark)
    }

    private var connectedPeer: MCPeerID? {
        nearby.connectedPeers.first
    }

    private var isConnected: Bool { connectedPeer != nil }

    private var invitationBinding: Binding<InvitationAlert?> {
        Binding(
            get: { nearby.invitationFrom.map(InvitationAlert.init) },
            set: { if $0 == nil { nearby.answerInvitation(accept: false) } }
        )
    }
}

private struct InvitationAlert: Identifiable {
    let value: String
    var id: String { value }
}

private struct ShareableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
