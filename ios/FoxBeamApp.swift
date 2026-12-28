import SwiftUI
import MultipeerConnectivity

@main
struct FoxBeamApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

final class NearbySession: NSObject, ObservableObject {
    private let service = "foxbeam-share"
    private let peerID = MCPeerID(displayName: UIDevice.current.name)
    private var session: MCSession!
    private var advertiser: MCNearbyServiceAdvertiser!
    private var browser: MCNearbyServiceBrowser!
    @Published var peers: [MCPeerID] = []
    @Published var status = "Ready to discover Apple devices"

    override init() {
        super.init()
        session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: service)
        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: service)
    }

    func start() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
        status = "Searching nearby Apple devices…"
    }

    func invite(_ peer: MCPeerID) {
        browser.invitePeer(peer, to: session, withContext: nil, timeout: 20)
        status = "Request sent to \(peer.displayName)"
    }
}

extension NearbySession: MCSessionDelegate, MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String : String]?) {
        DispatchQueue.main.async { if !self.peers.contains(peerID) { self.peers.append(peerID) } }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.peers.removeAll { $0 == peerID } }
    }
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { self.status = "Discovery error: \(error.localizedDescription)" }
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            invitationHandler(false, nil) // Never accept unknown peers automatically.
            self.status = "Incoming invitation from \(peerID.displayName). Approval UI is coming next."
        }
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { self.status = "Advertising error: \(error.localizedDescription)" }
    }
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async { self.status = "\(peerID.displayName): \(state == .connected ? "Connected" : state == .connecting ? "Connecting" : "Disconnected")" }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

struct ContentView: View {
    @StateObject private var nearby = NearbySession()
    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.06, blue: 0.12).ignoresSafeArea()
            VStack(spacing: 22) {
                Text("FoxBeam").font(.largeTitle.bold()).foregroundColor(.white)
                Text("Nearby sharing • Bluetooth + Wi-Fi").foregroundColor(.cyan)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 76)).foregroundColor(.cyan).padding(28)
                Text(nearby.status).foregroundColor(.white).multilineTextAlignment(.center)
                Button("Find nearby Apple devices") { nearby.start() }
                    .buttonStyle(.borderedProminent).tint(.cyan)
                List(nearby.peers, id: \.self) { peer in
                    Button(peer.displayName) { nearby.invite(peer) }
                }.scrollContentBackground(.hidden)
                Text("Prototype: Apple-device discovery only. Cross-platform Android transfer and the shared Wi-Fi protocol are not implemented yet.")
                    .font(.footnote).foregroundColor(.gray)
            }.padding()
        }
    }
}
