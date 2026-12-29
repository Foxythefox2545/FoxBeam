import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let appGroup = "group.com.foxythefox.foxbeam"
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let progress = UIActivityIndicatorView(style: .large)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.02, green: 0.06, blue: 0.12, alpha: 1)

        titleLabel.text = "FoxBeam"
        titleLabel.textColor = UIColor(red: 0.0, green: 0.82, blue: 0.96, alpha: 1)
        titleLabel.font = .boldSystemFont(ofSize: 28)
        titleLabel.textAlignment = .center

        detailLabel.text = "Preparing shared items…"
        detailLabel.textColor = .white
        detailLabel.numberOfLines = 0
        detailLabel.textAlignment = .center

        progress.startAnimating()
        let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel, progress])
        stack.axis = .vertical
        stack.spacing = 18
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        importSharedItems()
    }

    private func importSharedItems() {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
        ) else {
            finish("FoxBeam sharing storage is unavailable. Please reinstall FoxBeam.")
            return
        }

        let folder = container.appendingPathComponent("IncomingShares", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            finish("Could not prepare FoxBeam storage: \(error.localizedDescription)")
            return
        }

        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty else {
            finish("This app did not provide a supported item.")
            return
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var savedNames: [String] = []

        for provider in providers {
            let identifier = provider.registeredTypeIdentifiers.first
            guard let identifier else { continue }
            group.enter()
            provider.loadFileRepresentation(forTypeIdentifier: identifier) { sourceURL, error in
                defer { group.leave() }
                guard let sourceURL, error == nil else { return }
                let suggested = provider.suggestedName ?? sourceURL.lastPathComponent
                let safeName = URL(fileURLWithPath: suggested).lastPathComponent
                let destination = folder.appendingPathComponent(UUID().uuidString + "-" + safeName)
                do {
                    try FileManager.default.copyItem(at: sourceURL, to: destination)
                    lock.lock()
                    savedNames.append(safeName)
                    lock.unlock()
                } catch {
                    // Ignore this item and continue importing the remaining attachments.
                }
            }
        }

        group.notify(queue: .main) {
            self.progress.stopAnimating()
            if savedNames.isEmpty {
                self.finish("No file attachments could be imported.")
            } else {
                self.finish("Added \(savedNames.count) item(s) to FoxBeam. Open FoxBeam and connect to a nearby device to send them.")
            }
        }
    }

    private func finish(_ message: String) {
        DispatchQueue.main.async {
            self.progress.stopAnimating()
            self.detailLabel.text = message
            self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
        }
    }
}
