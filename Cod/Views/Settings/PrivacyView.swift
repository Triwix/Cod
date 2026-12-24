import SwiftUI

struct PrivacyView: View {
    var body: some View {
        CodList {
            Section {
                CodRowLabel("Stays on your iPhone", systemImage: "iphone", detail: "Cod doesn't upload your pictures, videos, documents or text")
                CodRowLabel("No ads, analytics or tracking", systemImage: "eye.slash", detail: "And there's no account to make")
                CodRowLabel("You decide what's kept", systemImage: "trash", detail: "Clear or delete it in Recents or Settings")
            }
            Section("What Cod keeps") {
                topic("How Cod handles your files", "cpu",
                      Text("Cod processes chosen images, local videos, PDF pages, typed/shared text, text recognition and barcode detection on your device. Cod doesn't upload them, and has no advertising, analytics or tracking."))
                topic("Saved cards and presets", "bookmark",
                      Text("Named text cards and tool/script presets are deliberate local saves, separate from History. They keep editable content, appearance and timing settings, and an original image when saved from text recognition. Delete them in Recents → Saved cards & presets. Delete Everything also removes these saves; clearing only recent items does not."))
                topic("Widgets and controls", "square.grid.2x2",
                      Text("Saved cards and a catalog of starred images are available to Cod's own widgets and controls through its shared local container. Their names appear in widgets and in the Shortcuts app, without their text or images. Removing a saved item makes its old Shortcut or control stop working until you choose another item. No iCloud sync or remote service is used."))
                topic("Images waiting to float", "square.and.arrow.down",
                      Text("Cod keeps one pending shared image in a local container used only by Cod and its Share extension. It is excluded from backups and removed after Picture in Picture starts successfully. A new share replaces the previous pending image. Failed or cancelled attempts remain available to retry or remove; old shares do not float automatically."))
                topic("Older shared images", "rectangle.stack",
                      Text("Images saved in Shared Images by an earlier test build remain until you remove them there. Clearing history does not remove a pending share or those older images."))
                topic("Recents", "clock.arrow.circlepath",
                      Text("History stores recent images, imported video copies and recognized text. Its limit covers images and videos. Recents also keeps up to 30 unstarred tool setups, including the text of scripts and the page images of documents and image sets, even while History is Off. Clear Recents, here and in Settings, removes all of these and recent web links. Starred items survive history limits, Off and clearing, unless you choose Delete Everything, Including Starred. History may be included in your device's normal backup. Original media in Photos or Files, saved Photos copies and images you send to other apps aren't deleted by clearing Cod's Recents."))
                topic("Drafts and scripts", "text.alignleft",
                      Text("Text and teleprompter drafts are saved locally between visits. Delete their text in the editor to clear a draft. Clearing Recents doesn't clear your draft. Imported scripts and ones opened from Recents are edited separately, and Delete Everything removes an unsaved edit to them. Selected PDFs are read to render pages; Cod doesn't keep a separate copy of the original PDF."))
                topic("Video and GIF copies", "film",
                      Text("Animated GIFs are converted locally into temporary videos for playback. Video cropping creates a temporary edited copy and does not modify the original. Scrolling references render only the selected image or bounded PDF page range locally."))
                topic("Documents", "doc.text",
                      Text("Word, PowerPoint, Excel and iWork documents are laid out on your iPhone and turned into PDF pages; text, Markdown and RTF files open as editable text. Nothing is uploaded."))
                topic("Video from a Link", "link",
                      Text("Video from a Link opens the page you choose in a private web view that keeps no cookies after it closes. The website receives your request and may load content from other companies. Up to 20 unstarred pages are listed in Recents, with their full address and title, until you remove them or clear Recents. With History Off, new pages aren't listed. A link shared to Cod opens by itself for up to 5 minutes. If you open Cod for something newer, or the link needs Cod Pro first, it waits on the Float screen for up to a day until you open or remove it. An expired link is deleted the next time Cod checks."))
            }
            Section("What Cod asks for") {
                topic("Photos and screenshots", "photo",
                      Text("The photo picker lets you choose an image or video without giving Cod access to your whole library. Reading the latest screenshot requires Photos permission. If you allowed it, Cod also checks for a newer screenshot when you return, and opens it for cropping or runs the instant action you chose in Settings. You can turn that check off in Settings. Saving to Photos asks for permission when needed."))
                topic("Clipboard", "doc.on.clipboard",
                      Text("Cod reads the clipboard only when you tap Paste, and writes when you choose a copy action. The Share extension doesn't use your clipboard to transfer images."))
                topic("Sharing and links", "square.and.arrow.up",
                      Text("Share, opening a scanned link, and the system Translate interface are explicit actions. The destination app, website or Apple service handles that data under its own policies."))
                topic("Shortcuts and notifications", "bell",
                      Text("Optional Shortcuts use the image you share or a screenshot you explicitly trigger. You approve installing them in Shortcuts. Optional local float notifications contain only a request identifier, with no image preview."))
                topic("Shortcut files and timers", "timer",
                      Text("Shortcut actions use only the input you supply. Files are copied to Cod's temporary folder and the copy is removed after it opens. Timers measure elapsed time locally; no timing data is sent anywhere. On iOS 26 or later, enabling Alarm when finished asks permission to schedule a local system alarm. Cod stores its identifier and finish time locally so you can cancel it even after reopening the app. A native countdown Live Activity also lets you cancel the timer. Keep running when PiP closes is on by default; turning it off makes closing PiP cancel that timer's alarm."))
            }
            Section("Location, device and Safari") {
                topic("Speedometer", "location",
                      Text("The Speedometer uses your location only while it's open or floating, after you allow it. Background updates run only while it floats. Cod shows your latest speed; locations are never saved or sent. Closing the Speedometer stops the updates."))
                topic("System Monitor", "gauge.with.dots.needle.33percent",
                      Text("System Monitor shows only the readings you turn on: battery, thermal state, download and upload rate, connection type, free storage, memory, CPU and Low Power Mode. Only the ones being shown are read, on your iPhone, and they're never saved or sent. Network rates come from byte counts, never the content or destination of your traffic."))
                topic("Safari extension", "safari",
                      Text("The Float Video with Cod Safari extension runs only after you turn it on in iPhone Settings. It looks for videos on pages, and their size, position and playback state, so it can show a Float button. It doesn't read text or forms, or store or send page content or browsing history."))
            }
            Section("Cod Pro") {
                topic("Purchases", "creditcard",
                      Text("Apple handles Cod Pro purchases, subscriptions and payment details. Cod receives the App Store's product details and its signed record of what you bought and whether it renews, and remembers on this iPhone only whether Pro is unlocked and by which kind of purchase. Manage or cancel a subscription in iPhone Settings → your name → Subscriptions."))
            }
            if let policyURL {
                Section {
                    Link(destination: policyURL) { CodRowLabel("Privacy policy and contact", systemImage: "arrow.up.forward.square") }
                }
            }
        }
        .codFormStyle()
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func topic(_ title: String, _ icon: String, _ text: Text) -> some View {
        DisclosureGroup {
            text.font(.subheadline).foregroundStyle(.secondary)
        } label: {
            CodRowLabel(title, systemImage: icon).foregroundStyle(Color.primary)
        }
        .tint(Color(.tertiaryLabel))
    }

    private var policyURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "CodPrivacyPolicyURL") as? String,
              let url = URL(string: value), url.scheme == "https", url.host != nil else { return nil }
        return url
    }
}
