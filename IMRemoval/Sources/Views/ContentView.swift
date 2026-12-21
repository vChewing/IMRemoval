// (c) 2023 and onwards The vChewing Project (MIT License).
// ====================
// This code is released under the MIT license (SPDX-License-Identifier: MIT)

import SwiftUI

// MARK: - ContentView

struct ContentView: View {
  @ObservedObject
  var viewModel = ViewModel.shared
  @State
  private var highlightedRoot: URL?
  @State
  private var highlightedUser: URL?
  @State
  private var sortOrder = [KeyPathComparator(\BundleItem.path)]
  @State
  private var alertState: AlertState = .null {
    willSet {
      switch newValue {
      case .null: showAlert = false
      default: showAlert = true
      }
    }
  }

  @State
  private var showAlert = false
  @State
  private var lastResult: TrashOperationResult?

  enum AlertState {
    case null
    case promptForRemoval
    case showingResult

    // MARK: Internal

    var title: String {
      switch self {
      case .null: ""
      case .promptForRemoval: "i18n:notice.willTrashTheTickedItems.title".i18n
      case .showingResult: "i18n:notice.result.title".i18n
      }
    }
  }

  var body: some View {
    VStack(spacing: 5) {
      statusBanner
      VSplitView {
        imeSection(global: true).frame(minHeight: 200)
        imeSection(global: false).frame(minHeight: 100)
      }
      .font(.system(.body).monospacedDigit())
      HStack {
        Spacer()
        Button("i18n:button.openPublicFolder") {
          openFolder(global: true)
        }
        Button("i18n:button.openUserSpaceFolder") {
          openFolder(global: false)
        }
        Button("i18n:button.rescan") {
          scan()
        }
        .disabled(viewModel.isProcessing)
        if viewModel.isProcessing {
          ProgressView().controlSize(.small)
        }
        Button {
          alertState = .promptForRemoval
        } label: {
          Label(title: { Text("i18n:button.removeTickedIME").bold() }, icon: { Image(systemName: "trash") })
        }
        .disabled(viewModel.nothingTicked || viewModel.isProcessing || !viewModel.pendingFinderURLs.isEmpty)
        .alert(alertState.title, isPresented: $showAlert) {
          switch alertState {
          case .null:
            EmptyView()
          case .promptForRemoval:
            Button("i18n:dialog.button.Cancel", role: .cancel) {
              alertState = .null
            }
            Button("i18n:dialog.button.OK") {
              beginTrash()
            }
          case .showingResult:
            if let result = lastResult, !result.runningItems.isEmpty {
              Button("i18n:dialog.button.terminateRunning") {
                _ = viewModel.terminateRunningItems(result.runningItems)
                alertState = .null
                lastResult = nil
              }
              Button("i18n:dialog.button.openKeyboardSettings") {
                openKeyboardSettings()
                alertState = .null
                lastResult = nil
              }
            }
            Button("i18n:dialog.button.OK", role: .cancel) {
              alertState = .null
              lastResult = nil
            }
          }
        } message: {
          switch alertState {
          case .null:
            EmptyView()
          case .promptForRemoval:
            promptMessage
          case .showingResult:
            resultMessage
          }
        }
      }.padding(.bottom, 10).padding([.horizontal], 10)
    }
    .frame(minWidth: 684, minHeight: 454, alignment: .center)
    .onAppear {
      scan()
    }
  }

  // MARK: Private

  private var tickedRootItems: [BundleItem] {
    viewModel.rootBundles.filter(\.ticked)
  }

  private var tickedUserItems: [BundleItem] {
    viewModel.userBundles.filter(\.ticked)
  }

  private var tickedRunningItems: [BundleItem] {
    (tickedRootItems + tickedUserItems).filter(\.isRunning)
  }

  @ViewBuilder
  private var statusBanner: some View {
    if !viewModel.pendingFinderURLs.isEmpty {
      bannerView(
        icon: "folder",
        text: String(format: "i18n:notice.finderGuidance.text".i18n, viewModel.pendingFinderURLs.count),
        action: viewModel.dismissPendingFinderGuidance
      )
    } else if let notice = viewModel.statusNotice {
      switch notice {
      case .finderGuidanceCompleted:
        bannerView(
          icon: "checkmark.circle",
          text: "i18n:notice.finderGuidance.completed".i18n,
          action: viewModel.dismissStatusNotice
        )
      case let .terminatedRunningApps(count):
        bannerView(
          icon: "checkmark.circle",
          text: String(format: "i18n:notice.terminatedApps".i18n, count),
          action: viewModel.dismissStatusNotice
        )
      }
    }
  }

  private func bannerView(icon: String, text: String, action: @escaping () -> ()) -> some View {
    HStack(spacing: 8) {
      Image(systemName: icon)
      Text(text)
      Spacer()
      Button("i18n:button.dismissNotice".i18n, action: action)
        .controlSize(.small)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(Color.accentColor.opacity(0.12))
    .clipShape(RoundedRectangle(cornerRadius: 6))
    .padding(.horizontal, 10)
    .padding(.top, 8)
  }

  @ViewBuilder
  private var promptMessage: some View {
    Text("i18n:notice.willTrashTheTickedItems.description".i18n)
    if !tickedUserItems.isEmpty {
      Text(String(format: "i18n:notice.prompt.directSection".i18n, tickedUserItems.count))
      ForEach(tickedUserItems) { item in
        Text("• \(item.title)")
      }
    }
    if !tickedRootItems.isEmpty {
      Text(String(format: "i18n:notice.prompt.guidedSection".i18n, tickedRootItems.count))
      ForEach(tickedRootItems) { item in
        Text("• \(item.title)")
      }
    }
    if !tickedRunningItems.isEmpty {
      Text(String(format: "i18n:notice.prompt.runningWarning".i18n, tickedRunningItems.count))
      ForEach(tickedRunningItems) { item in
        Text("• \(item.title)")
      }
    }
  }

  @ViewBuilder
  private var resultMessage: some View {
    if let result = lastResult {
      if !result.trashedItems.isEmpty {
        Text(String(format: "i18n:notice.result.trashedCount".i18n, result.trashedItems.count))
      }
      if !result.finderAutomationMovedItems.isEmpty {
        Text(
          String(
            format: "i18n:notice.result.finderAutomationCount".i18n,
            result.finderAutomationMovedItems.count
          )
        )
      }
      if !result.guidedItems.isEmpty {
        Text(String(format: "i18n:notice.result.guidedCount".i18n, result.guidedItems.count))
        ForEach(result.guidedItems) { item in
          Text("• \(item.title)")
        }
      }
      if !result.failedItems.isEmpty {
        Text(String(format: "i18n:notice.result.failedCount".i18n, result.failedItems.count))
      }
      if result.finderAutomationErrorMessage != nil, !result.guidedItems.isEmpty {
        Text("i18n:notice.result.finderFallback".i18n)
      }
      if !result.runningItems.isEmpty {
        Text("i18n:notice.runningIMEs.description".i18n)
        ForEach(result.runningItems) { item in
          Text("• \(item.title)")
        }
      }
    }
  }

  @ViewBuilder
  private func imeSection(global: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(global ? "i18n:section.root.title".i18n : "i18n:section.user.title".i18n)
        .font(.headline)
        .padding(.horizontal, 8)
        .padding(.top, 6)
      switch global ? viewModel.rootScanState : viewModel.userScanState {
      case let .failed(message):
        scanFailureView(message: message, global: global)
      case .idle:
        ProgressView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      case .loaded:
        if (global ? viewModel.rootBundles : viewModel.userBundles).isEmpty {
          emptyStateView(global: global)
        } else if global {
          rootTable
        } else {
          userTable
        }
      }
    }
  }

  private func scanFailureView(message: String, global: Bool) -> some View {
    VStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle")
        .font(.largeTitle)
        .foregroundStyle(.secondary)
      Text("i18n:errorState.scanFailed.title".i18n)
        .font(.headline)
      Text("i18n:errorState.scanFailed.description".i18n)
        .multilineTextAlignment(.center)
      Text(message)
        .font(.caption)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      Button(openFolderButtonTitle(global: global)) {
        openFolder(global: global)
      }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func emptyStateView(global: Bool) -> some View {
    VStack(spacing: 8) {
      Image(systemName: "tray")
        .font(.largeTitle)
        .foregroundStyle(.secondary)
      Text("i18n:emptyState.noIMEs.title".i18n)
        .font(.headline)
      Text("i18n:emptyState.noIMEs.description".i18n)
        .multilineTextAlignment(.center)
      Button(openFolderButtonTitle(global: global)) {
        openFolder(global: global)
      }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private var rootTable: some View {
    Table(viewModel.rootBundles, selection: $highlightedRoot, sortOrder: $sortOrder) {
      TableColumn("　", value: \.ticked, comparator: BoolComparator()) { thisLine in
        HStack {
          if let index = viewModel.rootBundles.firstIndex(where: { thisLine.id == $0.id }) {
            AnyView(Toggle("　", isOn: $viewModel.rootBundles[index].ticked).labelsHidden())
          } else {
            AnyView(EmptyView())
          }
          thisLine.bundleIcon.onTapGesture(count: 2) {
            revealInFinder(thisLine)
          }
        }
      }.width(42)
      TableColumn("i18n:fieldName.imeTitle", value: \.title) { thisLine in
        HStack(spacing: 6) {
          Text(thisLine.title)
          if thisLine.isRunning {
            Text("i18n:badge.running".i18n)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }.onTapGesture(count: 2) {
          revealInFinder(thisLine)
        }
      }.width(170)
      TableColumn("i18n:fieldName.imeBundlePath.public", value: \.path) { thisLine in
        Text(thisLine.path).onTapGesture(count: 2) {
          revealInFinder(thisLine)
        }
      }
    }
  }

  @ViewBuilder
  private var userTable: some View {
    Table(viewModel.userBundles, selection: $highlightedUser, sortOrder: $sortOrder) {
      TableColumn("　", value: \.ticked, comparator: BoolComparator()) { thisLine in
        HStack {
          if let index = viewModel.userBundles.firstIndex(where: { thisLine.id == $0.id }) {
            AnyView(Toggle("　", isOn: $viewModel.userBundles[index].ticked).labelsHidden())
          } else {
            AnyView(EmptyView())
          }
          thisLine.bundleIcon.onTapGesture(count: 2) {
            revealInFinder(thisLine)
          }
        }
      }.width(42)
      TableColumn("i18n:fieldName.imeTitle", value: \.title) { thisLine in
        HStack(spacing: 6) {
          Text(thisLine.title)
          if thisLine.isRunning {
            Text("i18n:badge.running".i18n)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }.onTapGesture(count: 2) {
          revealInFinder(thisLine)
        }
      }.width(170)
      TableColumn("i18n:fieldName.imeBundlePath.currentUser", value: \.path) { thisLine in
        Text(thisLine.path).onTapGesture(count: 2) {
          revealInFinder(thisLine)
        }
      }
    }
  }

  private func revealInFinder(_ item: BundleItem) {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
  }

  private func openFolder(global: Bool) {
    let domainMask: FileManager.SearchPathDomainMask = global ? .localDomainMask : .userDomainMask
    let path = NSSearchPathForDirectoriesInDomains(.inputMethodsDirectory, domainMask, true).first
    guard let path = path else { return }
    NSWorkspace.shared.open(URL(fileURLWithPath: path))
  }

  private func openFolderButtonTitle(global: Bool) -> String {
    (global ? "i18n:button.openPublicFolder" : "i18n:button.openUserSpaceFolder").i18n
  }

  private func openKeyboardSettings() {
    let urlString: String
    if #available(macOS 13.0, *) {
      urlString = "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"
    } else {
      urlString = "x-apple.systempreferences:com.apple.preference.keyboard"
    }
    guard let url = URL(string: urlString) else { return }
    NSWorkspace.shared.open(url)
  }

  private func scan() {
    withAnimation {
      viewModel.scan(global: true)
      viewModel.scan(global: false)
    }
  }

  private func beginTrash() {
    viewModel.trash { result in
      lastResult = result
      if result.isEmpty {
        alertState = .null
      } else {
        alertState = .showingResult
      }
    }
  }

  private struct BoolComparator: SortComparator {
    typealias Compared = Bool

    var order: SortOrder = .forward

    func compare(_ lhs: Bool, _ rhs: Bool) -> ComparisonResult {
      switch (lhs, rhs) {
      case (true, false):
        return order == .forward ? .orderedDescending : .orderedAscending
      case (false, true):
        return order == .forward ? .orderedAscending : .orderedDescending
      default: return .orderedSame
      }
    }
  }
}

#Preview {
  ContentView()
}

extension String {
  fileprivate var i18n: String {
    NSLocalizedString(self, comment: "")
  }
}
