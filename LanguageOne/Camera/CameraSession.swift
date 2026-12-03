//
//  CameraSession.swift
//  LanguageOne
//
//  Created by tùng hoàng on 7/25/20.
//  Copyright © 2020 tung hoang. All rights reserved.
//
import AVFoundation

@objc protocol CameraSessionDelegate {
  func didOutput(_ sampleBuffer: CMSampleBuffer)
}

final class CameraSession: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
  weak var delegate: CameraSessionDelegate?

  private let session = AVCaptureSession()
  private let output = AVCaptureVideoDataOutput()
  /// Serializes configuration and start/stop off the main thread.
  private let sessionQueue = DispatchQueue(label: "camera.session")
  /// Serial, so frames reach WebRTC in capture order.
  private let videoQueue = DispatchQueue(label: "camera.video", qos: .userInteractive)
  private var isConfigured = false

  /// Idempotent: configures and starts the front camera once, off the main thread.
  func setupSession() {
    sessionQueue.async { [weak self] in
      guard let self = self, !self.isConfigured else { return }
      self.configure()
    }
  }

  private func configure() {
    session.beginConfiguration()
    session.sessionPreset = .medium

    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
      let input = try? AVCaptureDeviceInput(device: device),
      session.canAddInput(input) else {
        print("Camera input unavailable")
        session.commitConfiguration()
        return
    }
    session.addInput(input)

    output.alwaysDiscardsLateVideoFrames = true
    output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
    output.setSampleBufferDelegate(self, queue: videoQueue)
    if session.canAddOutput(output) {
      session.addOutput(output)
    }

    session.sessionPreset = .inputPriority
    session.usesApplicationAudioSession = false
    session.commitConfiguration()

    isConfigured = true
    session.startRunning()
  }

  func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
    delegate?.didOutput(sampleBuffer)
  }
}
