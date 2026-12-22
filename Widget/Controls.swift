import SwiftUI
import WidgetKit

// There is no polling or login data in the extension. The player resolves the
// toggle against the current song, even if the widget has been asleep for hours.
private struct ControlsEntry: TimelineEntry {
  var date = Date()
}

private struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> ControlsEntry { ControlsEntry() }
  func getSnapshot(in context: Context, completion: @escaping (ControlsEntry) -> Void) {
    completion(ControlsEntry())
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<ControlsEntry>) -> Void) {
    completion(Timeline(entries: [ControlsEntry()], policy: .never))
  }
}

struct RiffControlsView: View {
  @Environment(\.widgetRenderingMode) private var mode
  private let coral = Color(red: 1, green: 0.47, blue: 0.37)
  private var fullColor: Bool { mode == .fullColor }
  private var foreground: Color { fullColor ? .white : .primary }

  private func control(
    _ action: WidgetAction, _ systemName: String, _ label: String,
    size: CGFloat, diameter: CGFloat
  ) -> some View {
    Link(destination: action.url) {
      Image(systemName: systemName)
        .font(.system(size: size, weight: .semibold))
        .frame(width: diameter, height: diameter)
        .foregroundStyle(action == .toggle && fullColor ? Color.black : foreground)
        .background {
          Circle().fill(
            action == .toggle && fullColor
              ? coral : foreground.opacity(action == .toggle ? 0.25 : 0.09))
        }
        .padding(.horizontal, diameter >= 43 ? 9 : 3)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(label)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 2) {
        Link(destination: WidgetAction.open.url) {
          HStack(spacing: 7) {
            Image(systemName: "waveform")
              .font(.system(size: 19, weight: .bold))
              .foregroundStyle(fullColor ? coral : foreground)
              .widgetAccentable()
            Text("Riff").font(.system(size: 19, weight: .bold))
          }
          .foregroundStyle(foreground)
          .frame(height: 32)
        }
        .accessibilityLabel("Open Riff")
        Spacer()
        control(.queue, "list.bullet", "Play queue", size: 14, diameter: 32)
        control(.mini, "pip.enter", "Toggle mini player", size: 14, diameter: 32)
      }
      Spacer(minLength: 4)
      HStack(spacing: 3) {
        control(.previous, "backward.end.fill", "Previous track", size: 17, diameter: 43)
        control(.toggle, "playpause.fill", "Play or pause", size: 20, diameter: 54)
        control(.next, "forward.end.fill", "Next track", size: 17, diameter: 43)
      }
      Spacer(minLength: 2)
    }
    .buttonStyle(.plain)
    .widgetURL(WidgetAction.toggle.url)
  }
}

@main
struct RiffControls: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: WidgetAction.kind, provider: Provider()) { _ in
      RiffControlsView()
        .containerBackground(for: .widget) {
          LinearGradient(
            colors: [
              Color(red: 0.35, green: 0.18, blue: 0.21), Color(red: 0.09, green: 0.09, blue: 0.11),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
    .configurationDisplayName("Riff Controls")
    .description("Play, pause and change tracks. Open your queue or switch to the mini player.")
    .supportedFamilies([.systemMedium])
  }
}
