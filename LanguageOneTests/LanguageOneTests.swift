//
//  LanguageOneTests.swift
//  LanguageOneTests
//
//  Created by tùng hoàng on 7/25/20.
//  Copyright © 2020 tung hoang. All rights reserved.
//

import XCTest
import WebRTC
@testable import LanguageOne

final class SignalingMessageTests: XCTestCase {

  func testRoundTripPreservesAllFields() throws {
    let message = SignalingMessage(
      type: .candidate,
      sessionDescription: SDP(sdp: "v=0"),
      candidate: Candidate(sdp: "candidate:1", sdpMLineIndex: 2, sdpMid: "0"),
      receivedId: "receiver",
      senderId: "sender")

    let data = try JSONEncoder().encode(message)
    let decoded = try JSONDecoder().decode(SignalingMessage.self, from: data)

    XCTAssertEqual(decoded.type, .candidate)
    XCTAssertEqual(decoded.sessionDescription?.sdp, "v=0")
    XCTAssertEqual(decoded.candidate?.sdp, "candidate:1")
    XCTAssertEqual(decoded.candidate?.sdpMLineIndex, 2)
    XCTAssertEqual(decoded.candidate?.sdpMid, "0")
    XCTAssertEqual(decoded.receivedId, "receiver")
    XCTAssertEqual(decoded.senderId, "sender")
  }

  /// Other devices read these exact keys from Firestore, so the wire format must not change.
  func testEncodedKeysMatchFirestoreSchema() throws {
    let message = SignalingMessage(type: .offer, sessionDescription: SDP(sdp: "s"), candidate: nil, receivedId: nil, senderId: "id")
    let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(message)) as? [String: Any]

    XCTAssertEqual(Set(object?.keys.map { $0 } ?? []), Set(["type", "sessionDescription", "candidate", "receivedId", "senderId"]))
    XCTAssertEqual(object?["type"] as? String, "offer")
  }

  func testSignalingTypeMapsRTCSdpTypes() {
    XCTAssertEqual(SignalingType.initWith(rtcType: .offer), .offer)
    XCTAssertEqual(SignalingType.initWith(rtcType: .answer), .answer)
    XCTAssertEqual(SignalingType.initWith(rtcType: .prAnswer), .candidate)
  }

  func testDecodeSignalingParsesValidJSON() throws {
    let json = #"{"type":"answer","sessionDescription":{"sdp":"x"},"candidate":null,"receivedId":null,"senderId":"abc"}"#
    let message = try XCTUnwrap(DataManager.decodeSignaling(json))

    XCTAssertEqual(message.type, .answer)
    XCTAssertEqual(message.senderId, "abc")
  }

  func testDecodeSignalingReturnsNilForInvalidJSON() {
    XCTAssertNil(DataManager.decodeSignaling("not json"))
    XCTAssertNil(DataManager.decodeSignaling(#"{"type":"unknown"}"#))
  }
}

final class RoomModelTests: XCTestCase {
  func testRoomDecodesFromFirestoreField() throws {
    let room = try JSONDecoder().decode(Room.self, from: Data(#"{"room":"Lobby"}"#.utf8))
    XCTAssertEqual(room.room, "Lobby")
  }
}
