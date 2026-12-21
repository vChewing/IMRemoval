// (c) 2023 and onwards The vChewing Project (MIT License).
// ====================
// This code is released under the MIT license (SPDX-License-Identifier: MIT)

import AppKit
import FolderMonitor
import SwiftUI

// MARK: - ScanState

public enum ScanState: Equatable {
  case idle
  case loaded
  case failed(String)
}

// MARK: - StatusNotice

public enum StatusNotice: Equatable {
  case finderGuidanceCompleted
  case terminatedRunningApps(Int)
}

// MARK: - TrashOperationResult

public struct TrashOperationResult {
  public let trashedItems: [BundleItem]
  public let guidedItems: [BundleItem]
  public let failedItems: [BundleItem]
  public let runningItems: [BundleItem]
  public let finderAutomationMovedItems: [BundleItem]
  public let finderAutomationErrorMessage: String?

  public var isEmpty: Bool {
    trashedItems.isEmpty && guidedItems.isEmpty && failedItems.isEmpty && runningItems.isEmpty
      && finderAutomationMovedItems.isEmpty
  }
}

// MARK: - ViewModel

public class ViewModel: ObservableObject {
  // MARK: Lifecycle

  private init() {
    let pathRoot = NSSearchPathForDirectoriesInDomains(.inputMethodsDirectory, .localDomainMask, true).first
    if let pathRoot = pathRoot, FileManager.default.fileExists(atPath: pathRoot) {
      self.folderMonitorRoot = .init(url: URL(fileURLWithPath: pathRoot))
      folderMonitorRoot?.folderDidChange = { [weak self] in
        self?.scheduleScan(global: true)
      }
      folderMonitorRoot?.startMonitoring()
    }

    let pathUser = NSSearchPathForDirectoriesInDomains(.inputMethodsDirectory, .userDomainMask, true).first
    if let pathUser = pathUser, FileManager.default.fileExists(atPath: pathUser) {
      self.folderMonitorUser = .init(url: URL(fileURLWithPath: pathUser))
      folderMonitorUser?.folderDidChange = { [weak self] in
        self?.scheduleScan(global: false)
      }
      folderMonitorUser?.startMonitoring()
    }
  }

  deinit {
    folderMonitorRoot?.stopMonitoring()
    folderMonitorUser?.stopMonitoring()
  }

  // MARK: Public

  public static let shared = ViewModel()

  @Published
  public private(set) var rootScanState: ScanState = .idle

  @Published
  public private(set) var userScanState: ScanState = .idle

  @Published
  public private(set) var isProcessing = false

  @Published
  public private(set) var pendingFinderURLs: [URL] = []

  @Published
  public private(set) var statusNotice: StatusNotice?

  public var nothingTicked: Bool {
    rootBundles.filter(\.ticked).count + userBundles.filter(\.ticked).count == 0
  }

  public func scan(global: Bool) {
    onMain { [weak self] in
      self?.performScan(global: global)
    }
  }

  public func trash(completion: @escaping (TrashOperationResult) -> ()) {
    onMain { [weak self] in
      guard let self = self else { return }
      guard !self.isProcessing else { return }
      self.isProcessing = true
      self.statusNotice = nil
      let rootTicked = self.rootBundles.filter(\.ticked)
      let userTicked = self.userBundles.filter(\.ticked)

      DispatchQueue.global(qos: .userInitiated).async {
        var trashedItems: [BundleItem] = []
        var failedUserItems: [BundleItem] = []
        for item in userTicked {
          do {
            try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            trashedItems.append(item)
          } catch {
            failedUserItems.append(item)
          }
        }

        let finish: (FinderTrashHelper.Outcome?) -> () = { outcome in
          self.onMain {
            self.isProcessing = false
            var automationMoved: [BundleItem] = []
            var automationFailed: [BundleItem] = []
            var automationError: String?
            if let outcome = outcome {
              automationMoved = rootTicked.filter { outcome.movedURLs.contains($0.url) }
              automationFailed = rootTicked.filter { outcome.failedURLs.contains($0.url) }
              automationError = outcome.errorMessage
            }
            let guidedItems = automationFailed + failedUserItems
            let finderURLs = guidedItems.map(\.url)
            if finderURLs.isEmpty {
              self.pendingFinderURLs = []
            } else {
              self.pendingFinderURLs = finderURLs
              NSWorkspace.shared.activateFileViewerSelecting(finderURLs)
            }
            if !rootTicked.isEmpty { self.scan(global: true) }
            if !userTicked.isEmpty { self.scan(global: false) }
            let runningItems = self.runningItems(for: rootTicked + userTicked)
            let result = TrashOperationResult(
              trashedItems: trashedItems,
              guidedItems: guidedItems,
              failedItems: failedUserItems,
              runningItems: runningItems,
              finderAutomationMovedItems: automationMoved,
              finderAutomationErrorMessage: automationError
            )
            completion(result)
          }
        }

        if rootTicked.isEmpty {
          finish(nil)
        } else {
          FinderTrashHelper.moveToTrash(rootTicked.map(\.url), completion: finish)
        }
      }
    }
  }

  @discardableResult
  public func terminateRunningItems(_ items: [BundleItem]) -> Int {
    let identifiers = Set(items.compactMap(\.identifier))
    guard !identifiers.isEmpty else { return 0 }
    var terminatedCount = 0
    for app in NSWorkspace.shared.runningApplications {
      guard let identifier = app.bundleIdentifier, identifiers.contains(identifier) else { continue }
      if app.terminate() {
        terminatedCount += 1
      }
    }
    if terminatedCount > 0 {
      statusNotice = .terminatedRunningApps(terminatedCount)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
        guard let self = self else { return }
        self.scan(global: true)
        self.scan(global: false)
      }
    }
    return terminatedCount
  }

  public func dismissPendingFinderGuidance() {
    pendingFinderURLs = []
  }

  public func dismissStatusNotice() {
    statusNotice = nil
  }

  // MARK: Internal

  @Published
  var rootBundles: [BundleItem] = []
  @Published
  var userBundles: [BundleItem] = []

  // MARK: Private

  private var folderMonitorRoot: FolderMonitor?
  private var folderMonitorUser: FolderMonitor?
  private var rootScanDebounce: DispatchWorkItem?
  private var userScanDebounce: DispatchWorkItem?

  private func onMain(_ block: @escaping () -> ()) {
    if Thread.isMainThread {
      block()
    } else {
      DispatchQueue.main.async(execute: block)
    }
  }

  private func scheduleScan(global: Bool) {
    let work = DispatchWorkItem { [weak self] in
      guard let self = self else { return }
      self.scan(global: global)
    }
    onMain { [weak self] in
      guard let self = self else { return }
      if global {
        self.rootScanDebounce?.cancel()
        self.rootScanDebounce = work
      } else {
        self.userScanDebounce?.cancel()
        self.userScanDebounce = work
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }
  }

  private func performScan(global: Bool) {
    let domainMask: FileManager.SearchPathDomainMask = global ? .localDomainMask : .userDomainMask
    let directories = NSSearchPathForDirectoriesInDomains(.inputMethodsDirectory, domainMask, true)
    let runningIdentifiers = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    var foundItems: [BundleItem] = []
    var failureMessage: String?

    for pathStr in directories {
      do {
        let contents = try FileManager.default.contentsOfDirectory(atPath: pathStr)
        for contentStr in contents {
          guard !contentStr.hasPrefix(".") else { continue }
          let url = URL(fileURLWithPath: pathStr).appendingPathComponent(contentStr)
          var isDirectory: ObjCBool = false
          guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                isDirectory.boolValue
          else { continue }
          let hasInfoPlist = FileManager.default.fileExists(
            atPath: url.appendingPathComponent("Contents/Info.plist").path
          )
          guard url.pathExtension.lowercased() == "app" || hasInfoPlist else { continue }
          guard let bundle = Bundle(url: url) else { continue }
          var item = bundle.asBundleItem
          item.isRunning = bundle.bundleIdentifier.map { runningIdentifiers.contains($0) } ?? false
          foundItems.append(item)
        }
      } catch let error as NSError
        where error.domain == NSCocoaErrorDomain
        && (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError) {
        continue
      } catch {
        failureMessage = error.localizedDescription
      }
    }

    let existing = global ? rootBundles : userBundles
    var tickedByURL: [URL: Bool] = [:]
    existing.forEach { tickedByURL[$0.url] = $0.ticked }

    let merged = foundItems.map { item -> BundleItem in
      var item = item
      item.ticked = tickedByURL[item.url] ?? false
      return item
    }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }

    let newState: ScanState = failureMessage.map { .failed($0) } ?? .loaded
    if global {
      rootBundles = merged
      rootScanState = newState
    } else {
      userBundles = merged
      userScanState = newState
    }
    updatePendingFinderTracking()
  }

  private func updatePendingFinderTracking() {
    guard !pendingFinderURLs.isEmpty else { return }
    let existingURLs = Set((rootBundles + userBundles).map(\.url))
    let remaining = pendingFinderURLs.filter { existingURLs.contains($0) }
    if remaining.isEmpty {
      pendingFinderURLs = []
      statusNotice = .finderGuidanceCompleted
    } else if remaining.count != pendingFinderURLs.count {
      pendingFinderURLs = remaining
    }
  }

  private func runningItems(for items: [BundleItem]) -> [BundleItem] {
    let identifiers = Set(items.compactMap(\.identifier))
    guard !identifiers.isEmpty else { return [] }
    var seen = Set<String>()
    var result: [BundleItem] = []
    for app in NSWorkspace.shared.runningApplications {
      guard let identifier = app.bundleIdentifier, identifiers.contains(identifier),
            seen.insert(identifier).inserted
      else { continue }
      result.append(app.asBundleItem)
    }
    return result
  }
}

// MARK: - BundleItem

public struct BundleItem: Hashable, Identifiable {
  // MARK: Lifecycle

  public init(
    ticked: Bool = false,
    title: String,
    url: URL,
    iconString: String,
    identifier: String?,
    executableName: String?,
    isRunning: Bool = false
  ) {
    self.ticked = ticked
    self.title = title
    self.url = url
    self.iconString = iconString
    self.identifier = identifier
    self.executableName = executableName
    self.isRunning = isRunning
    self.path = url.path
  }

  // MARK: Public

  public var ticked: Bool
  public var title: String
  public var url: URL
  public var path: String
  public var iconString: String
  public var identifier: String?
  public var executableName: String?
  public var isRunning: Bool

  public var id: URL { url }

  public var bundleIcon: some View {
    if let nsImage = NSImage(contentsOfFile: iconString) {
      Image(nsImage: nsImage).resizable().frame(width: 16, height: 16)
    } else {
      Image(.appIconFallback).resizable().frame(width: 16, height: 16)
    }
  }
}

extension Bundle {
  public var asBundleItem: BundleItem {
    .init(
      title: bundleTitle, url: bundleURL,
      iconString: iconPath,
      identifier: bundleIdentifier,
      executableName: executableURL?.lastPathComponent
    )
  }

  public var bundleTitle: String {
    (localizedInfoDictionary ?? infoDictionary)?["CFBundleName"] as? String ?? bundleURL.lastPathComponent
  }

  public var iconPath: String {
    var iconStr = infoDictionary?["CFBundleIconFile"] as? String ?? "AppIcon"
    if iconStr.suffix(5).lowercased() != ".icns" {
      iconStr.append(".icns")
    }
    let result = bundleURL.appendingPathComponent("Contents/Resources/\(iconStr)").path
    return result
  }
}

extension NSRunningApplication {
  public var asBundleItem: BundleItem {
    guard let url = bundleURL, let bundle = Bundle(url: url) else {
      return .init(
        title: bundleTitle, url: bundleURL ?? executableURL ?? URL(fileURLWithPath: "/dev/null"),
        iconString: iconPath,
        identifier: bundleIdentifier,
        executableName: executableURL?.lastPathComponent,
        isRunning: true
      )
    }
    var item = bundle.asBundleItem
    item.isRunning = true
    return item
  }

  public var bundleTitle: String {
    guard let url = bundleURL, let bundle = Bundle(url: url) else { return "PID: \(processIdentifier)" }
    return bundle.bundleTitle
  }

  public var iconPath: String {
    guard let url = bundleURL, let bundle = Bundle(url: url) else { return "" }
    return bundle.iconPath
  }
}
