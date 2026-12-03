//
//  WebRTCClient.swift
//  LanguageOne
//
//  Created by tùng hoàng on 7/25/20.
//  Copyright © 2020 tung hoang. All rights reserved.
//

import UIKit
import WebRTC

protocol WebRTCClientDelegate {
  func didGenerateCandidate(iceCandidate: RTCIceCandidate)
  func didIceConnectionStateChanged(iceConnectionState: RTCIceConnectionState)
  func didOpenDataChannel()
  func didReceiveData(data: Data)
  func didReceiveMessage(message: String)
  func didConnectWebRTC()
  func didDisconnectWebRTC()
}

class WebRTCClient: NSObject, RTCPeerConnectionDelegate, RTCDataChannelDelegate {

  /// Creating a factory is expensive, so it is built once and reused across calls.
  private lazy var peerConnectionFactory: RTCPeerConnectionFactory = WebRTCClient.makePeerConnectionFactory()
  private var peerConnection: RTCPeerConnection?
  private var videoCapturer: RTCVideoCapturer?
  private var localVideoTrack: RTCVideoTrack?
  private var remoteVideoTrack: RTCVideoTrack?
  private var localAudioTrack: RTCAudioTrack?
  private var localRenderView: RTCEAGLVideoView?
  private var remoteRenderView: RTCEAGLVideoView?
  private var remoteStream: RTCMediaStream?
  private var dataChannel: RTCDataChannel?
  private var channels: (video: Bool, audio: Bool, datachannel: Bool) = (false, false, false)

  var delegate: WebRTCClientDelegate?
  var recipentId: String?
  public private(set) var isConnected: Bool = false

  private static let iceServers = ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302", "stun:stun2.l.google.com:19302"]

  override init() {
    super.init()
    print("WebRTC Client initialize")
  }

  deinit {
    print("WebRTC Client Deinit")
    self.peerConnection = nil
  }

  func renderRemoteVideo(to renderer: RTCEAGLVideoView) {
    remoteRenderView = renderer
  }

  func renderLocalVideo(to renderer: RTCEAGLVideoView) {
    localRenderView = renderer
  }

  // MARK: - Public functions

  func setup(videoTrack: Bool, audioTrack: Bool, dataChannel: Bool) {
    print("set up")
    self.channels = (videoTrack, audioTrack, dataChannel)

    // TODO: You have to setup view before add local track
    setupLocalTracks()
    startLocalVideo()
    if self.channels.video, let renderer = localRenderView {
      localVideoTrack?.add(renderer)
    }
  }

  // MARK: Connect

  func connect(onSuccess: @escaping (RTCSessionDescription) -> Void) {
    self.peerConnection = makePeerConnectionWithLocalMedia(streamId: "stream0")
    makeOffer(onSuccess: onSuccess)
  }

  // MARK: HangUp

  func disconnect() {
    peerConnection?.close()
  }

  // MARK: Signaling Event

  func receiveOffer(offerSDP: RTCSessionDescription, onCreateAnswer: @escaping (RTCSessionDescription) -> Void) {
    if peerConnection == nil {
      print("offer received, create peerconnection")
      self.peerConnection = makePeerConnectionWithLocalMedia(streamId: "stream0")
    }

    print("set remote description")
    peerConnection?.setRemoteDescription(offerSDP) { [weak self] err in
      if let error = err {
        print("failed to set remote offer SDP", error)
        return
      }
      print("succeed to set remote offer SDP")
      self?.makeAnswer(onCreateAnswer: onCreateAnswer)
    }
  }

  func receiveAnswer(answerSDP: RTCSessionDescription) {
    peerConnection?.setRemoteDescription(answerSDP) { err in
      if let error = err {
        print("failed to set remote answer SDP", error)
      }
    }
  }

  func receiveCandidate(candidate: RTCIceCandidate) {
    peerConnection?.add(candidate)
  }

  // MARK: DataChannel Event

  func sendMessge(message: String) {
    guard let dataChannel = dataChannel else {
      print("no data channel")
      return
    }
    guard dataChannel.readyState == .open, let data = message.data(using: .utf8) else {
      print("data channel is not ready state")
      return
    }
    dataChannel.sendData(RTCDataBuffer(data: data, isBinary: false))
  }

  func sendData(data: Data) {
    guard let dataChannel = dataChannel, dataChannel.readyState == .open else { return }
    dataChannel.sendData(RTCDataBuffer(data: data, isBinary: true))
  }

  func captureCurrentFrame(sampleBuffer: CMSampleBuffer) {
    (videoCapturer as? RTCCustomFrameCapturer)?.capture(sampleBuffer)
  }

  func captureCurrentFrame(pixelBuffer: CVPixelBuffer) {
    (videoCapturer as? RTCCustomFrameCapturer)?.capture(pixelBuffer)
  }

  // MARK: - Private functions

  private static func makePeerConnectionFactory() -> RTCPeerConnectionFactory {
    #if targetEnvironment(simulator)
    print("setup vp8 codec")
    let encoderFactory: RTCVideoEncoderFactory = RTCSimluatorVideoEncoderFactory()
    let decoderFactory: RTCVideoDecoderFactory = RTCSimulatorVideoDecoderFactory()
    #else
    let encoderFactory: RTCVideoEncoderFactory = RTCDefaultVideoEncoderFactory()
    let decoderFactory: RTCVideoDecoderFactory = RTCDefaultVideoDecoderFactory()
    #endif
    return RTCPeerConnectionFactory(encoderFactory: encoderFactory, decoderFactory: decoderFactory)
  }

  /// Creates a peer connection, attaches the enabled local media and data channel.
  private func makePeerConnectionWithLocalMedia(streamId: String) -> RTCPeerConnection? {
    let config = RTCConfiguration()
    config.iceServers = [RTCIceServer(urlStrings: WebRTCClient.iceServers)]
    guard let pc = peerConnectionFactory.peerConnection(with: config, constraints: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil), delegate: self) else {
      print("failed to create peer connection")
      return nil
    }

    if channels.video, let track = localVideoTrack {
      pc.add(track, streamIds: [streamId])
    }
    if channels.audio, let track = localAudioTrack {
      pc.add(track, streamIds: [streamId])
    }
    if channels.datachannel {
      dataChannel = setupDataChannel(on: pc)
      dataChannel?.delegate = self
    }
    return pc
  }

  // MARK: - Local Media

  private func setupLocalTracks() {
    if channels.video {
      localVideoTrack = createVideoTrack()
    }
    if channels.audio {
      localAudioTrack = createAudioTrack()
    }
  }

  private func createAudioTrack() -> RTCAudioTrack {
    let audioSource = peerConnectionFactory.audioSource(with: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil))
    return peerConnectionFactory.audioTrack(with: audioSource, trackId: "audio0")
  }

  /// Simulator only: plays the bundled sample video as the camera feed.
  private func startLocalVideo() {
    guard let capturer = videoCapturer as? RTCFileVideoCapturer else { return }
    print("setup file video capturer")
    guard Bundle.main.path(forResource: "sample.mp4", ofType: nil) != nil else {
      print("file did not faund")
      return
    }
    capturer.startCapturing(fromFileNamed: "sample.mp4") { err in
      print(err)
    }
  }

  private func createVideoTrack() -> RTCVideoTrack {
    let videoSource = peerConnectionFactory.videoSource()
    #if targetEnvironment(simulator)
    print("now runnnig on simulator...")
    videoCapturer = RTCFileVideoCapturer(delegate: videoSource)
    #else
    videoCapturer = RTCCustomFrameCapturer(delegate: videoSource)
    #endif
    return peerConnectionFactory.videoTrack(with: videoSource, trackId: "video0")
  }

  // MARK: - Local Data

  private func setupDataChannel(on pc: RTCPeerConnection) -> RTCDataChannel? {
    let config = RTCDataChannelConfiguration()
    config.channelId = 0
    return pc.dataChannel(forLabel: "dataChannel", configuration: config)
  }

  // MARK: - Signaling Offer/Answer

  private func makeOffer(onSuccess: @escaping (RTCSessionDescription) -> Void) {
    peerConnection?.offer(for: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)) { [weak self] sdp, err in
      if let error = err {
        print("error with make offer", error)
        return
      }
      guard let self = self, let offerSDP = sdp, let pc = self.peerConnection else { return }
      print("make offer, created local sdp")
      pc.setLocalDescription(offerSDP) { err in
        if let error = err {
          print("error with set local offer sdp", error)
          return
        }
        print("succeed to set local offer SDP")
        onSuccess(offerSDP)
      }
    }
  }

  private func makeAnswer(onCreateAnswer: @escaping (RTCSessionDescription) -> Void) {
    peerConnection?.answer(for: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)) { [weak self] answerSDP, err in
      if let error = err {
        print("failed to create local answer SDP", error)
        return
      }
      print("succeed to create local answer SDP")
      guard let self = self, let answerSDP = answerSDP, let pc = self.peerConnection else { return }
      pc.setLocalDescription(answerSDP) { err in
        if let error = err {
          print("failed to set local ansewr SDP", error)
          return
        }
        print("succeed to set local answer SDP")
        onCreateAnswer(answerSDP)
      }
    }
  }

  // MARK: - Connection Events

  private func onConnected() {
    isConnected = true
    DispatchQueue.main.async {
      self.remoteRenderView?.isHidden = false
      self.delegate?.didConnectWebRTC()
    }
  }

  private func onDisConnected() {
    isConnected = false
    DispatchQueue.main.async {
      print("--- on dis connected ---")
      self.peerConnection?.close()
      self.peerConnection = nil
      self.remoteRenderView?.isHidden = true
      self.dataChannel = nil
      self.delegate?.didDisconnectWebRTC()
    }
  }
}

// MARK: - PeerConnection Delegates

extension WebRTCClient {
  func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {
    print("signaling state changed: ", stateChanged)
  }

  func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
    if (newState == .connected || newState == .completed) && !isConnected {
      onConnected()
    }
    DispatchQueue.main.async {
      self.delegate?.didIceConnectionStateChanged(iceConnectionState: newState)
    }
  }

  func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {
    print("did add stream")
    remoteStream = stream

    if let track = stream.videoTracks.first {
      print("video track faund")
      remoteVideoTrack = track
      if let renderer = remoteRenderView {
        track.add(renderer)
      }
    }

    if let audioTrack = stream.audioTracks.first {
      print("audio track faund")
      audioTrack.source.volume = 8
    }
  }

  func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
    delegate?.didGenerateCandidate(iceCandidate: candidate)
  }

  func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {
    print("--- did remove stream ---")
  }

  func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {
    delegate?.didOpenDataChannel()
  }

  func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}

  func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

  func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}
}

// MARK: - RTCDataChannelDelegate

extension WebRTCClient {
  func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
    DispatchQueue.main.async {
      if buffer.isBinary {
        self.delegate?.didReceiveData(data: buffer.data)
      } else if let text = String(data: buffer.data, encoding: .utf8) {
        self.delegate?.didReceiveMessage(message: text)
      }
    }
  }

  func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {
    print("data channel did change state")
  }
}
