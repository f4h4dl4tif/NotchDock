import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct IDBox: Identifiable { let id: UUID }

struct ItemsEditor: View {
    @Binding var dock: DockConfig
    @VState private var showLibrary = false
    @VState private var showLink = false
    @VState private var editing: IDBox?
    @ObservedObject private var running = RunningApps.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dock.items += Pickers.apps().map { DockItem.app($0) } } label: { Label("App", systemImage: "plus.app") }
                Menu {
                    ForEach(running.apps, id: \.processIdentifier) { app in
                        if let p = app.bundleURL?.path {
                            Button(app.localizedName ?? p) { dock.items.append(.app(p)) }
                        }
                    }
                } label: { Label("Running App", systemImage: "app.badge.checkmark") }
                .fixedSize()
                Button { if let f = Pickers.folder() { dock.items.append(.folder(f)) } } label: {
                    Label("Folder Stack", systemImage: "folder.badge.plus")
                }
                Button { showLink = true } label: { Label("Link", systemImage: "link") }
                Button { showLibrary = true } label: { Label("Widget", systemImage: "square.grid.2x2") }
                Button { dock.items.append(.separator()) } label: { Label("Separator", systemImage: "line.diagonal") }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            List {
                ForEach($dock.items) { $item in
                    ItemRow(item: $item,
                            onOptions: { editing = IDBox(id: item.id) },
                            onDelete: { let id = item.id; dock.items.removeAll { $0.id == id } })
                }
                .onMove { dock.items.move(fromOffsets: $0, toOffset: $1) }
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                loadFileURLs(providers) { dock.items += DockStore.items(for: $0) }
                return true
            }

            Text("Drag rows to reorder · drop apps, files or folders onto the list · drop an image onto a row to set its icon")
                .font(.caption).foregroundStyle(.secondary).padding(8)
        }
        .sheet(isPresented: $showLibrary) {
            WidgetLibraryView(
                onAdd: { dock.items.append(.widget($0)) },
                onAddFolder: { if let f = Pickers.folder() { dock.items.append(.folder(f)) } },
                onAddLink: { showLibrary = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showLink = true } })
        }
        .sheet(isPresented: $showLink) {
            LinkSheet { url, title in dock.items.append(.link(url, title: title)) }
        }
        .sheet(item: $editing) { box in
            if let idx = dock.items.firstIndex(where: { $0.id == box.id }) {
                ItemOptionsSheet(item: $dock.items[idx])
            }
        }
    }
}

struct ItemThumb: View {
    let item: DockItem
    var body: some View {
        Group {
            if item.kind == .separator {
                Rectangle().fill(Color.secondary.opacity(0.5)).frame(width: 2, height: 20)
            } else if let img = IconProvider.icon(for: item) {
                Image(nsImage: img).resizable().interpolation(.high).scaledToFit()
            } else if item.kind == .widget, item.widget == .trash {
                Image(nsImage: NSImage(named: NSImage.trashEmptyName) ?? NSImage()).resizable().scaledToFit()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.15))
                    Image(systemName: item.widget?.symbol ?? "link").foregroundStyle(Color.accentColor)
                }
            }
        }
        .frame(width: 28, height: 28)
    }
}

struct ItemRow: View {
    @Binding var item: DockItem
    let onOptions: () -> Void
    let onDelete: () -> Void
    @VState private var targeted = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            ItemThumb(item: item)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayName)
                Text(item.kindLabel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if item.customIconPath != nil {
                Text("Custom icon").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            }
            if item.supportsCustomIcon {
                Menu {
                    Button("Choose Custom Icon…") { if let p = Pickers.image() { item.customIconPath = p } }
                    if item.customIconPath != nil { Button("Reset to Default Icon") { item.customIconPath = nil } }
                } label: { Image(systemName: "photo") }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Custom icon")
            }
            if item.hasOptions {
                Button(action: onOptions) { Image(systemName: "slider.horizontal.3") }
                    .buttonStyle(.borderless).help("Options")
            }
            Button(action: onDelete) { Image(systemName: "trash") }
                .buttonStyle(.borderless).help("Remove")
        }
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(targeted ? 0.15 : 0)))
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            guard item.supportsCustomIcon else { return false }
            loadFileURLs(providers) { urls in
                guard let url = urls.first, let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
                      let p = DockStore.shared.importIcon(from: url) else { return }
                item.customIconPath = p
            }
            return true
        }
    }
}

// MARK: - Options sheet

struct ItemOptionsSheet: View {
    @Binding var item: DockItem
    @Environment(\.dismiss) private var dismiss
    @VState private var stripeKey = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ItemThumb(item: item)
                Text(item.displayName).font(.headline)
                Spacer()
            }
            .padding()
            Form {
                Section("General") {
                    TextField("Label", text: Binding(get: { item.title ?? "" }, set: { item.title = $0.isEmpty ? nil : $0 }),
                              prompt: Text(defaultName))
                    if item.kind == .link {
                        TextField("URL", text: Binding(get: { item.url ?? "" }, set: { item.url = $0 }))
                    }
                    if item.kind == .app || item.kind == .folder {
                        LabeledContent("Path") {
                            HStack {
                                Text(item.path ?? "—").lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                                Button("Change…") {
                                    if item.kind == .folder { if let f = Pickers.folder() { item.path = f } }
                                    else if let a = Pickers.apps().first { item.path = a }
                                }
                            }
                        }
                    }
                }
                widgetOptions
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 480, height: 460)
        .onAppear {
            if item.widget == .stripe { stripeKey = Keychain.get(account: StripeModel.account(for: item.id)) ?? "" }
        }
    }

    private var defaultName: String {
        var copy = item; copy.title = nil; return copy.displayName
    }

    private func opt(_ key: String, _ def: String) -> Binding<String> {
        Binding(get: { item.options[key] ?? def }, set: { item.options[key] = $0 })
    }
    private func flag(_ key: String) -> Binding<Bool> {
        Binding(get: { item.options[key] == "1" }, set: { item.options[key] = $0 ? "1" : "0" })
    }
    private func number(_ key: String, _ def: Int) -> Binding<Int> {
        Binding(get: { Int(item.options[key] ?? "") ?? def }, set: { item.options[key] = String($0) })
    }

    @ViewBuilder private var widgetOptions: some View {
        if item.kind == .folder {
            Section("Folder Stack") {
                Picker("Sort by", selection: opt("sort", "dateAdded")) {
                    Text("Date Added").tag("dateAdded")
                    Text("Date Modified").tag("modified")
                    Text("Name").tag("name")
                }
                Text("Drop files on the folder icon to move them in (hold ⌥ to copy).").font(.caption).foregroundStyle(.secondary)
            }
        }
        switch item.widget {
        case .clock:
            Section("Clock") {
                Toggle("24-hour time", isOn: flag("h24"))
                Toggle("Show seconds", isOn: flag("seconds"))
            }
        case .pomodoro:
            Section("Pomodoro") {
                Stepper("Focus: \(number("work", 25).wrappedValue) min", value: number("work", 25), in: 1...120)
                Stepper("Break: \(number("break", 5).wrappedValue) min", value: number("break", 5), in: 1...60)
            }
        case .metronome:
            Section("Metronome") {
                Stepper("Tempo: \(number("bpm", 120).wrappedValue) BPM", value: number("bpm", 120), in: 30...300)
            }
        case .network:
            Section("Network") {
                Toggle("Show public IP (asks api.ipify.org)", isOn: flag("public"))
                Text("The Wi-Fi name appears when macOS grants NotchDock Location access.").font(.caption).foregroundStyle(.secondary)
            }
        case .liveDock:
            Section("Live Dock") {
                Picker("Show", selection: opt("mode", "running")) {
                    Text("Running apps only").tag("running")
                    Text("Full Dock (pinned + running)").tag("full")
                }
                .pickerStyle(.radioGroup)
            }
        case .clickCounter:
            Section("Counter") {
                LabeledContent("Count", value: item.options["count"] ?? "0")
                Button("Reset Counter") { item.options["count"] = "0" }
            }
        case .pet:
            Section("Pet") {
                TextField("Name", text: opt("name", "Dot"))
                Button("Feed Now") { item.options["lastFed"] = String(Date().timeIntervalSince1970) }
            }
        case .stripe:
            Section {
                Picker("Show", selection: opt("metric", "today")) {
                    Text("Today's revenue").tag("today")
                    Text("Balance (available + pending)").tag("balance")
                }
                SecureField("Restricted API key (rk_…)", text: $stripeKey)
                Button("Save Key to Keychain") {
                    Keychain.set(stripeKey, account: StripeModel.account(for: item.id))
                    WidgetRuntime.shared.stripe(for: item).start(metric: item.options["metric"] ?? "today")
                }
            } header: { Text("Stripe") } footer: {
                Text("Use a restricted key with read access to Balance and Balance Transactions. It's stored only in your macOS Keychain.")
            }
        case .appsStack:
            Section("Apps in Stack") {
                ForEach(item.paths, id: \.self) { p in
                    HStack {
                        Image(nsImage: IconProvider.fileIcon(p)).resizable().frame(width: 20, height: 20)
                        Text(FileManager.default.displayName(atPath: p))
                        Spacer()
                        Button { item.paths.removeAll { $0 == p } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
                Button("Add Apps…") { item.paths += Pickers.apps().filter { !item.paths.contains($0) } }
            }
        case .shelf:
            Section("Shelf") {
                LabeledContent("Files on shelf", value: "\(item.paths.count)")
                Button("Clear Shelf") { item.paths.removeAll() }
            }
        default:
            EmptyView()
        }
    }
}

// MARK: - Link sheet

struct LinkSheet: View {
    let onAdd: (String, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @VState private var url = "https://"
    @VState private var title = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Link").font(.headline)
            TextField("URL", text: $url).textFieldStyle(.roundedBorder)
            TextField("Label (optional)", text: $title).textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add") { onAdd(url, title); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(url.trimmingCharacters(in: .whitespaces).count < 4)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

// MARK: - Widget library

struct WidgetLibraryView: View {
    let onAdd: (WidgetKind) -> Void
    let onAddFolder: () -> Void
    let onAddLink: () -> Void
    @Environment(\.dismiss) private var dismiss
    @VState private var added: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Widget Library").font(.title2.weight(.semibold))
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding()
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(WidgetCategory.allCases) { cat in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(cat.rawValue).font(.headline).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
                                ForEach(WidgetKind.allCases.filter { $0.category == cat }) { kind in
                                    card(title: kind.title, symbol: kind.symbol, summary: kind.summary, id: kind.rawValue) {
                                        onAdd(kind)
                                    }
                                }
                                if cat == .files {
                                    card(title: "Folder Stack", symbol: "folder", summary: "Any folder as a stack. Drop files in to move them.", id: "folder") {
                                        onAddFolder()
                                    }
                                    card(title: "Link", symbol: "link", summary: "Open a website or deep link in one click.", id: "link") {
                                        onAddLink()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .frame(width: 700, height: 560)
    }

    private func card(title: String, symbol: String, summary: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            added.insert(id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { added.remove(id) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9).fill(Color.black)
                    Image(systemName: added.contains(id) ? "checkmark" : symbol)
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
