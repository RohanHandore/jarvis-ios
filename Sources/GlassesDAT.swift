//
//  GlassesDAT.swift
//  Jarvis
//
//  Meta Wearables Device Access Toolkit: the glasses' own camera, so a look is
//  a lens still rather than a phone photo. Developer Mode only until the release
//  channel exists, so every failure degrades to the phone camera instead of
//  blocking the question.
//

import Foundation
import MWDATCamera
import MWDATCore
import UIKit

enum GlassesError: LocalizedError {
  case notRegistered
  case noDevice
  case permissionDenied
  case sessionFailed(String)
  case streamFailed(String)
  case captureFailed
  case timeout

  var errorDescription: String? {
    switch self {
    case .notRegistered: return "The glasses are not registered with Jarvis yet."
    case .noDevice: return "No glasses are connected."
    case .permissionDenied: return "Camera permission for the glasses was refused."
    case .sessionFailed(let why): return "Could not open a session with the glasses: \(why)"
    case .streamFailed(let why): return "Could not start the glasses camera: \(why)"
    case .captureFailed: return "The glasses did not return a photo."
    case .timeout: return "The glasses took too long to answer."
    }
  }
}

/// One owned session and stream, reused for a short while so repeated looks do
/// not pay the BLE setup cost each time.
@MainActor
final class GlassesDAT {
  static let shared = GlassesDAT()

  private let wearables: WearablesInterface = Wearables.shared
  private let deviceSelector: AutoDeviceSelector
  private var session: DeviceSession?
  private var camera: MWDATCamera.Camera?
  private let tokens = ListenerTokenBag()
  private var idleTimer: Task<Void, Never>?
  private var pendingPhoto: CheckedContinuation<Data, Error>?

  private init() {
    deviceSelector = AutoDeviceSelector(wearables: Wearables.shared)
  }

  // MARK: - Startup

  /// Call once, before any scene builds.
  static func configure() {
    do {
      try Wearables.configure()
    } catch {
      NSLog("[Glasses] configure failed: \(error.localizedDescription)")
    }
  }

  var registrationState: RegistrationState { wearables.registrationState }

  func registrationStates() -> AsyncStream<RegistrationState> {
    wearables.registrationStateStream()
  }

  func register() async throws {
    try await wearables.startRegistration()
  }

  /// Every URL the Meta AI app hands back, unchanged.
  @discardableResult
  func handle(_ url: URL) -> Bool {
    (try? wearables.handleUrl(url)) ?? false
  }

  // MARK: - Permission

  func cameraPermission() async -> PermissionStatus {
    (try? await wearables.checkPermissionStatus(.camera)) ?? .denied
  }

  @discardableResult
  func requestCamera() async -> Bool {
    (try? await wearables.requestPermission(.camera)) == .granted
  }

  // MARK: - A still from the lens

  func captureStill() async throws -> Data {
    idleTimer?.cancel()
    defer { armIdleTimer() }

    guard wearables.registrationState == .registered else { throw GlassesError.notRegistered }
    if await cameraPermission() != .granted, await !requestCamera() {
      throw GlassesError.permissionDenied
    }
    guard !wearables.devices.isEmpty else { throw GlassesError.noDevice }

    try startSessionIfNeeded()
    try await startStreamIfNeeded()

    return try await withThrowingTaskGroup(of: Data.self) { group in
      group.addTask { try await self.awaitPhoto() }
      group.addTask {
        try await Task.sleep(nanoseconds: 10_000_000_000)
        throw GlassesError.timeout
      }
      let first = try await group.next()!
      group.cancelAll()
      return first
    }
  }

  // MARK: - Session and stream

  private func startSessionIfNeeded() throws {
    if let session, session.state == .started || session.state == .starting { return }
    stopAll()
    do throws(DeviceSessionError) {
      let new = try wearables.createSession(deviceSelector: deviceSelector)
      session = new
      new.statePublisher.listen { [weak self] state in
        Task { @MainActor in
          guard let self, state == .stopped else { return }
          self.stopAll()
        }
      }.store(in: tokens)
      try new.start()
    } catch {
      session = nil
      throw GlassesError.sessionFailed(String(describing: error))
    }
  }

  private func startStreamIfNeeded() async throws {
    if camera != nil, camera?.stream.state == .streaming { return }
    guard let session, session.state == .started else { throw GlassesError.sessionFailed("session not up") }
    let config = StreamConfiguration(
      videoCodec: VideoCodec.hvc1,
      resolution: StreamingResolution.low,
      frameRate: 24
    )
    do {
      guard let newCamera = try session.addCamera(config: config) else { throw GlassesError.streamFailed("no camera") }
      camera = newCamera
      newCamera.stream.photoDataPublisher.listen { [weak self] data in
        Task { @MainActor in self?.finishPhoto(.success(data)) }
      }.store(in: tokens)
      newCamera.stream.errorPublisher.listen { [weak self] error in
        Task { @MainActor in self?.finishPhoto(.failure(GlassesError.streamFailed("\(error)"))) }
      }.store(in: tokens)
      newCamera.stream.start()
      try await waitForStream()
    } catch let error as GlassesError {
      throw error
    } catch {
      throw GlassesError.streamFailed(error.localizedDescription)
    }
  }

  private func waitForStream() async throws {
    for _ in 0..<40 {
      if camera?.stream.state == .streaming { return }
      try await Task.sleep(nanoseconds: 250_000_000)
    }
    throw GlassesError.streamFailed("never reached streaming")
  }

  private func awaitPhoto() async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
      pendingPhoto = continuation
      guard camera?.stream.capturePhoto(format: .jpeg) == true else {
        finishPhoto(.failure(GlassesError.captureFailed))
        return
      }
    }
  }

  private func finishPhoto(_ result: Result<Data, Error>) {
    guard let continuation = pendingPhoto else { return }
    pendingPhoto = nil
    continuation.resume(with: result)
  }

  // MARK: - Teardown

  private func armIdleTimer() {
    idleTimer?.cancel()
    idleTimer = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 25_000_000_000)
      guard !Task.isCancelled else { return }
      self?.stopAll()
    }
  }

  func stopAll() {
    camera?.stop()
    camera = nil
    session?.stop()
    session = nil
    tokens.clear()
  }
}
