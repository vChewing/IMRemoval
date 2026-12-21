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
  private var highlightedRunning: URL?
  @State
  private var sortOrder = [KeyPathComparator(\BundleItem.path)]
  @State
  private var runningResults: [BundleItem] = []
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

  enum AlertState {
    case null
    case promptForRemoval
    case listingRunningIMEsThatRemoved

    // MARK: Internal

    var title: String {
      switch self {
      case .null: ""
      case .promptForRemoval: "i18n:notice.willTrashTheTickedItems.title".i18n
      case .listingRunningIMEsThatRemoved: "i18n:notice.runningIMEs".i18n
      }
    }

    var message: String? {
      switch self {
      case .null: nil
      case .promptForRemoval: "i18n:notice.willTrashTheTickedItems.description".i18n
      case .listingRunningIMEsThatRemoved: nil
      }
    }
  }

  var body: some View {
    VStack(spacing: 5) {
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
        Button {
          alertState = .promptForRemoval
        } label: {
          Label(title: { Text("i18n:button.removeTickedIME").bold() }, icon: { Image(systemName: "trash") })
        }
        .disabled(viewModel.nothingTicked)
        .alert(alertState.title, isPresented: $showAlert) {
          Button("i18n:dialog.button.OK") {
            switch alertState {
            case .listingRunningIMEsThatRemoved:
              alertState = .null
              runningResults.removeAll()
            case .null: break
            case .promptForRemoval:
              runningResults = viewModel.trash()
              if runningResults.isEmpty {
                alertState = .null
              } else {
                alertState = .listingRunningIMEsThatRemoved
              }
            }
          }
          if alertState == .promptForRemoval {
            Button("i18n:dialog.button.Cancel") {
              alertState = .null
            }
          }
        } message: {
          switch alertState {
          case .null: EmptyView()
          case .promptForRemoval:
            if let msg = alertState.message {
              Text(msg)
            }
          case .listingRunningIMEsThatRemoved:
            ForEach(runningResults) { resultItem in
              HStack {
                Text("\(resultItem.title) -> \(resultItem.path)")
              }
            }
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

  @ViewBuilder
  private func imeSection(global: Bool) -> some View {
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
        Text(thisLine.title).onTapGesture(count: 2) {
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
        Text(thisLine.title).onTapGesture(count: 2) {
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

  private func scan() {
    withAnimation {
      viewModel.scan(global: true)
      viewModel.scan(global: false)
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
