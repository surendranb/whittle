import SwiftUI

/// Hosts the main window plus the keyboard-shortcuts sheet without needing
/// property-wrapper state in the App struct.
struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ContentView()
            .sheet(isPresented: Binding(
                get: { model.showShortcuts },
                set: { model.showShortcuts = $0 }
            )) {
                KeyboardShortcutsView()
            }
    }
}

struct KeyCap: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Layout.secondaryFill, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
            .fixedSize()
    }
}

/// Compact shortcut reminder under the photo grid, with a link to the full list.
struct KeyboardHintBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: Layout.s) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Layout.m) {
                    shortcut("←", "→", "move")
                    shortcut("Space", nil, "zoom")
                    shortcut("A", nil, "accept")
                    shortcut("Return", nil, "keep")
                    shortcut("Delete", nil, "discard")
                }
                .padding(.vertical, 1)
            }
            Button("All shortcuts") { model.showShortcuts = true }
                .buttonStyle(.link)
                .font(.caption)
                .fixedSize()
                .help("Show all keyboard shortcuts (⌘/)")
        }
        .padding(.horizontal, Layout.m)
        .padding(.vertical, Layout.s)
    }

    private func shortcut(_ first: String, _ second: String?, _ title: String) -> some View {
        HStack(spacing: 4) {
            KeyCap(label: first)
            if let second { KeyCap(label: second) }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .fixedSize()
    }
}

struct KeyboardShortcutsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.l) {
            Text("Keyboard shortcuts").font(.title2.bold())
            section("Review a group", rows: [
                (["←", "→"], "Move focus to the previous or next photo"),
                (["Space"], "Zoom the focused photo in or out"),
                (["Return"], "Keep the focused photo"),
                (["K"], "Toggle keep on the focused photo"),
                (["Delete"], "Discard the focused photo"),
                (["D"], "Toggle discard on the focused photo"),
                (["A"], "Accept the suggestion for this group"),
                (["Esc"], "Close the zoomed photo")
            ])
            section("App", rows: [
                (["⌘", "R"], "Scan the selected date range"),
                (["⌘", ","], "Open AI settings"),
                (["⌘", "/"], "Show this list")
            ])
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(Layout.l)
        .frame(width: 480)
    }

    private func section(_ title: String, rows: [(keys: [String], label: String)]) -> some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            Text(title).font(.headline)
            ForEach(rows, id: \.label) { row in
                HStack(alignment: .firstTextBaseline, spacing: Layout.m) {
                    HStack(spacing: 4) {
                        ForEach(row.keys, id: \.self) { KeyCap(label: $0) }
                    }
                    .frame(width: 110, alignment: .leading)
                    Text(row.label).font(.callout)
                    Spacer()
                }
            }
        }
    }
}
