import AppKit
import SwiftUI

/// Shown once as a sheet on the main window when a user opens Latent for the first time with an empty catalog.
struct WelcomeView: View {
    let model: DarkroomViewModel

    var body: some View {
        VStack(spacing: 14) {
            if let icon = DarkroomTheme.appIcon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
            }

            Text("Welcome to Latent")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 12) {
                Text("Latent develops your RAW photos the way film would. The guide takes one photo from RAW file to export in about five minutes.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.84))
                    .lineSpacing(3)
                Text("You can always find it in the Help menu.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.white.opacity(0.6))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Start") {
                    model.dismissWelcome()
                }
                .keyboardShortcut(.cancelAction)
                .controlSize(.large)

                Button("Open the Guide") {
                    model.openGuideFromWelcome()
                }
                .buttonStyle(.borderedProminent)
                .tint(DarkroomTheme.amberFill)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
            }
            .padding(.top, 6)
        }
        .padding(28)
        .frame(width: 400)
        .background(AllowQuitOnSheet())
        .preferredColorScheme(.dark)
    }
}

/// Lets `⌘Q` quit Latent while this sheet is open (AppKit sheets block termination by default).
private struct AllowQuitOnSheet: NSViewRepresentable {
    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) {}

    final class View: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.preventsApplicationTerminationWhenModal = false
        }
    }
}
